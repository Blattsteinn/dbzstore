class DashboardController < ApplicationController
    before_action :authenticate_admin!

    # Overview periods: key => [days ending today, label]. 7 days is the default.
    PERIODS = {
      "7d"  => [ 7, "7 days" ],
      "30d" => [ 30, "30 days" ],
      "12m" => [ 365, "12 months" ]
    }.freeze
    STATS_WINDOW = PERIODS.fetch("7d").first # default overview window, in days

    # Order statuses that represent a completed sale (money actually earned).
    # Deliberately excludes pending / refunded.
    SOLD_STATUSES = Order::PURCHASED_STATUSES

    ORDER_STATUSES = Order::STATUSES
    VISIBILITIES   = %w[live hidden private on_hold].freeze

    def index
        @period = PERIODS.key?(params[:period]) ? params[:period] : "7d"
        days, @period_label = PERIODS.fetch(@period)

        # The overview reports the selected period as of today, not all-time totals.
        @window_start = (days - 1).days.ago.beginning_of_day
        @window_end   = Time.current.end_of_day
        window = @window_start..@window_end

        @stats = overview_stats(window, days)

        latest = Order.includes(order_items: :product).order(created_at: :desc).limit(6)
        @latest_orders = latest.where(created_at: window).to_a
        @latest_in_window = @latest_orders.any?
        @latest_orders = latest.to_a unless @latest_in_window
    end

    def products_index
        # Default to dokkan when opening the page without an explicit filter;
        # an explicit blank ("All games") shows every game.
        @game_name = params.key?(:game_name) ? params[:game_name].presence : "dokkan"
        @tab = params[:tab] == "tags" ? "tags" : "products"

        if @tab == "tags"
            @tags = Tag.includes(:game, :product_tags).order(:name)
            @tags = @tags.for_game_name(@game_name) if @game_name.present?
        else
            @reorder = params[:reorder].present?
            @q = params[:q].to_s.strip
            @visibility = params[:visibility].presence_in(VISIBILITIES)

            @products = Product.includes(:variants, :tags)
            @products = @products.where(game_name: @game_name) if @game_name.present?
            # Reorder mode always shows the whole game, so priorities are renumbered consistently.
            unless @reorder
                @products = @products.where(visibility: @visibility) if @visibility
                @products = @products.where("products.title ILIKE ?", "%#{Product.sanitize_sql_like(@q)}%") if @q.present?
            end
            @products = @products.order(:priority, :id)
        end

        render "dashboard/product/products_index"
    end

    def orders_index
        @q = params[:q].to_s.strip
        @status = Array(params[:status]).compact_blank & ORDER_STATUSES
        @game_name = params[:game_name].to_s.presence

        base = @game_name ? Order.for_game_name(@game_name) : Order.all
        if @q.present?
            term = "%#{Order.sanitize_sql_like(@q)}%"
            base = base.where("orders.email ILIKE :term OR orders.public_id ILIKE :term OR orders.contact_information ILIKE :term", term: term)
        end

        @status_counts = base.group(:status).count
        @total_count   = @status_counts.values.sum

        scope = base.includes(order_items: [:product, :variant]).order(created_at: :desc)
        scope = scope.where(status: @status) if @status.any?
        @pagy, @orders = pagy(:offset, scope, limit: 25)
        render "dashboard/order/orders_index"
    end

    def order_show
        @order = Order.includes(order_items: [:product, :variant, :serial]).find(params[:id])
        render "dashboard/order/order_show"
    end

    def games_index
        @games = Game.with_attached_image.order(:created_at)
        @product_counts = Product.group(:game_name).count
        render "dashboard/game/games_index"
    end

    def faq_index
        @faqs = Faq.all
        render "dashboard/faq/faq_index"
    end

    def response_templates_index
        @response_templates = ResponseTemplate.order(:title, :id)
        render "dashboard/response_template/response_templates_index"
    end

    GRANULARITIES = %w[hour day week].freeze
    SECTIONS      = %w[traffic sales product_views ai_export].freeze
    # Fixed (non-interpolated) SQL per granularity so nothing is built from params.
    BUCKET_SQL = {
      "hour" => Arel.sql("date_trunc('hour', started_at)"),
      "day"  => Arel.sql("date_trunc('day', started_at)"),
      "week" => Arel.sql("date_trunc('week', started_at)")
    }.freeze
    SALES_BUCKET_SQL = {
      "hour" => Arel.sql("date_trunc('hour', orders.created_at)"),
      "day"  => Arel.sql("date_trunc('day', orders.created_at)"),
      "week" => Arel.sql("date_trunc('week', orders.created_at)")
    }.freeze
    # Keep the generated series (and its SVG) a sane size; longer ranges
    # automatically step up to a coarser granularity.
    MAX_BUCKETS   = 200
    MAX_RANGE     = 366
    DEFAULT_RANGE = 6 # days back from the end date (7 days inclusive)

    # Single merged analytics page with switchable Traffic / Sales / Product Views tabs.
    def analytics
        @section = SECTIONS.include?(params[:section]) ? params[:section] : "traffic"

        load_range
        case @section
        when "traffic"       then load_traffic
        when "product_views" then load_product_views
        when "sales"         then load_sales
        end
    end

    # Legacy URLs — these pages are merged into the Analytics page.
    def visitors
        redirect_to dashboard_analytics_path(request.query_parameters.to_h)
    end

    def product_views
        redirect_to dashboard_analytics_path(request.query_parameters.to_h)
    end

    def discount_index
        @discounts = Discount.order(created_at: :desc)
        render "dashboard/discount/discount_index"
    end

    def expenses_index
        @tab = params[:tab].presence_in(%w[marketing repeating]) || "expenses"
        @monthly_cents = RecurringExpense.sum(:amount)

        case @tab
        when "repeating"
            @recurring_expenses = RecurringExpense.order(:day, :name, :id).to_a
        when "marketing"
            scope = Expense.where(category: Expense::DURATION_CATEGORY)
            @total_cents = scope.sum(:amount)
            @pagy, @expenses = pagy(:offset, scope.order(spent_on: :desc, id: :desc), limit: 25)
            @order_totals = Expense.order_totals(@expenses)
        else
            @category = params[:category].presence_in(Expense::CATEGORIES)
            @this_month_cents = Expense.where(spent_on: Date.current.all_month).sum(:amount)
            @last_month_cents = Expense.where(spent_on: Date.current.last_month.all_month).sum(:amount)
            @category_counts  = Expense.group(:category).count

            scope = @category ? Expense.where(category: @category) : Expense.all
            @total_cents = scope.sum(:amount)
            @pagy, @expenses = pagy(:offset, scope.order(spent_on: :desc, id: :desc), limit: 25)
        end

        render "dashboard/expense/expenses_index"
    end

    def expense_show
        @expense = Expense.with_duration.find(params[:id])
        orders   = @expense.orders

        @net_cents    = orders.joins(:order_items).sum(Order::ITEM_NET_SQL)
        @fee_cents    = orders.joins(:order_items).sum(Order::ITEM_FEE_SQL)
        @cost_cents   = orders.joins(:order_items).sum(Order::ITEM_COST_SQL)
        @awaiting_fee = orders.awaiting_fee.count
        @previous_count     = @expense.previous_orders.count
        @previous_net_cents = @expense.previous_orders.joins(:order_items).sum(Order::ITEM_NET_SQL)

        @pagy, @orders = pagy(:offset, orders.includes(order_items: [:product, :variant]).order(created_at: :desc), limit: 25)
        render "dashboard/expense/expense_show"
    end

    private

    # --- Overview ----------------------------------------------------------------

    OVERVIEW_BUCKETS = {
      "day"   => { orders: Arel.sql("date_trunc('day', orders.created_at)"),
                   visits: Arel.sql("date_trunc('day', started_at)"),
                   events: Arel.sql("date_trunc('day', time)") },
      "month" => { orders: Arel.sql("date_trunc('month', orders.created_at)"),
                   visits: Arel.sql("date_trunc('month', started_at)"),
                   events: Arel.sql("date_trunc('month', time)") }
    }.freeze

    # Totals, previous-period totals and sparkline series for the stat cards.
    # Plain values only, so the hash caches cleanly.
    def overview_stats(window, days)
        previous = (window.begin - days.days)..(window.begin - 1.second)
        bucket   = days > 31 ? "month" : "day"
        sql      = OVERVIEW_BUCKETS.fetch(bucket)
        dates    = bucket_dates(window, bucket)

        revenue  = ->(range) { Order.where(status: "paid", created_at: range).joins(:order_items) }
        orders   = ->(range) { Order.where(created_at: range) }
        visits   = ->(range) { Ahoy::Visit.where(started_at: range) }
        views    = ->(range) { Ahoy::Event.where(name: "Viewed product", time: range) }

        top_view = views.call(window).where.not("properties->>'title' IS NULL")
            .group(Arel.sql("properties->>'title'")).count.max_by { |_, count| count }

        {
            revenue:         revenue.call(window).sum(Order::ITEM_NET_SQL),
            stripe_fees:     revenue.call(window).sum(Order::ITEM_FEE_SQL),
            order_costs:     revenue.call(window).sum(Order::ITEM_COST_SQL),
            awaiting_fee:    orders.call(window).awaiting_fee.count,
            prev_revenue:    revenue.call(previous).sum(Order::ITEM_NET_SQL),
            revenue_series:  fill_series(dates, revenue.call(window).group(sql[:orders]).sum(Order::ITEM_NET_SQL)),
            orders:          orders.call(window).count,
            prev_orders:     orders.call(previous).count,
            orders_series:   fill_series(dates, orders.call(window).group(sql[:orders]).count),
            visitors:        visits.call(window).distinct.count(:visitor_token),
            prev_visitors:   visits.call(previous).distinct.count(:visitor_token),
            visitors_series: fill_series(dates, visits.call(window).group(sql[:visits]).distinct.count(:visitor_token)),
            views:           views.call(window).count,
            prev_views:      views.call(previous).count,
            views_series:    fill_series(dates, views.call(window).group(sql[:events]).count),
            top_view:        top_view,
            last_order_at:   Order.maximum(:created_at)
        }
    end

    def bucket_dates(window, bucket)
        dates = (window.begin.to_date..window.end.to_date)
        bucket == "month" ? dates.map(&:beginning_of_month).uniq : dates.to_a
    end

    # Values per bucket date (0 for empty buckets); date_trunc keys may be Time or String.
    def fill_series(dates, grouped)
        by_date = grouped.each_with_object(Hash.new(0)) do |(key, value), acc|
            time = key.is_a?(String) ? Time.zone.parse(key) : key
            acc[time.to_date] += value.to_i if time
        end
        dates.map { |date| by_date[date] }
    end

    # --- Analytics page sections ---------------------------------------------

    # Date range + granularity, shared by the analytics sections.
    def load_range
        @end_date   = parse_date(params[:end_date])   || Date.current
        default_start = @section == "traffic" ? @end_date : @end_date - DEFAULT_RANGE
        @start_date = parse_date(params[:start_date]) || default_start

        @start_date, @end_date = @end_date, @start_date if @start_date > @end_date
        @start_date = @end_date - MAX_RANGE.days if (@end_date - @start_date) > MAX_RANGE

        @range_start = @start_date.beginning_of_day
        @range_end   = @end_date.end_of_day

        requested = if GRANULARITIES.include?(params[:granularity])
          params[:granularity]
        elsif @section == "sales"
          "day"
        else
          default_granularity(@range_start, @range_end)
        end
        @granularity, @granularity_adjusted = effective_granularity(requested, @range_start, @range_end)
    end

    def load_traffic
        visits = Ahoy::Visit.where(started_at: @range_start..@range_end)

        @unique_visitors   = visits.distinct.count(:visitor_token)

        # Previous period of equal length, ending right before the current range.
        span       = @range_end - @range_start
        prev_end   = @range_start - 1.second
        prev_start = prev_end - span
        previous   = Ahoy::Visit.where(started_at: prev_start..prev_end)

        @prev_unique_visitors = previous.distinct.count(:visitor_token)

        @series = build_series(visits)

        @top_landing_pages = breakdown(visits, :landing_page, blank: "Unknown")
        @top_os            = breakdown(visits, :os)
        @top_devices       = breakdown(visits, :device_type)
        @top_countries     = breakdown(visits, :country)

        @pagy, @visits = pagy(:offset,
                              visits
                                .select("ahoy_visits.*, (SELECT COUNT(*) FROM ahoy_events WHERE ahoy_events.visit_id = ahoy_visits.id) AS events_count")
                                .order(started_at: :desc),
                              limit: 20, page_key: "visits_page")
    end

    def load_product_views
        scope = Ahoy::Event.includes(:visit)
            .where(name: "Viewed product")
            .where(time: @range_start..@range_end)
            .order(time: :desc)

        @pagy_views, @views = pagy(:offset, scope, limit: 25, page_key: "views_page")

        # Most-viewed products within the selected range (grouped by the event's product id).
        top = Ahoy::Event.where(name: "Viewed product")
            .where(time: @range_start..@range_end)
            .where.not("properties->>'product' IS NULL")
            .group("properties->>'product'")
            .count
            .sort_by { |_, count| -count }
            .first(10)

        @top_counts = top
        @top_products = Product.where(id: top.map { |id, _| id.to_i }).index_by(&:id)

        # Resolve products for the current page of events in one query (for linking).
        page_ids = @views.map { |e| e.properties&.[]("product") }.compact.map(&:to_i).uniq
        @page_products = Product.where(id: page_ids).index_by(&:id)
    end

    def load_sales
        items = OrderItem.joins(:order).where(orders: { status: SOLD_STATUSES, created_at: @range_start..@range_end })

        @sales = items
            .left_joins(:product)
            .group("order_items.product_id", "products.title", "products.game_name")
            .select(
                "order_items.product_id AS product_id",
                "products.title AS product_title",
                "products.game_name AS game_name",
                "SUM(order_items.quantity) AS sold_count",
                "SUM(#{Order::ITEM_NET_SQL}) AS revenue_cents",
                "SUM(#{Order::ITEM_FEE_SQL}) AS fee_cents",
                "SUM(#{Order::ITEM_COST_SQL}) AS cost_cents"
            )
            .order(Arel.sql("revenue_cents DESC"))
            .to_a

        sales_by_bucket = items.group(SALES_BUCKET_SQL.fetch(@granularity))
            .pluck(
                SALES_BUCKET_SQL.fetch(@granularity),
                Arel.sql("COUNT(DISTINCT orders.id)"),
                Arel.sql("SUM(#{Order::ITEM_NET_SQL})"),
                Arel.sql("SUM(#{Order::ITEM_FEE_SQL})"),
                Arel.sql("SUM(#{Order::ITEM_COST_SQL})")
            )
            .each_with_object({}) do |(time, count, revenue, fees, costs), buckets|
                bucket_time = time.is_a?(String) ? Time.zone.parse(time) : time.to_time
                buckets[bucket_time.utc.to_i] = { sales: count, revenue_cents: revenue, fee_cents: fees, cost_cents: costs } if bucket_time
            end

        @sales_series = build_bucket_series do |key|
            sales_by_bucket.fetch(key, { sales: 0, revenue_cents: 0, fee_cents: 0, cost_cents: 0 })
        end
        @total_revenue_cents = @sales.sum { |row| row.revenue_cents.to_i }
        @total_fee_cents     = @sales.sum { |row| row.fee_cents.to_i }
        @total_cost_cents    = @sales.sum { |row| row.cost_cents.to_i }
        @awaiting_fee        = Order.awaiting_fee.where(created_at: @range_start..@range_end).count
        @total_sold          = @sales.sum { |row| row.sold_count.to_i }
        @sales_count         = items.distinct.count("orders.id")
        @products_sold       = @sales.count { |row| row.product_id.present? }
        @best_seller         = @sales.first
    end

    def parse_date(value)
        return nil if value.blank?

        Date.parse(value.to_s)
    rescue ArgumentError, TypeError
        nil
    end

    # Granularity step and the truncated column Postgres should group by.
    def bucket_step(granularity)
        { "hour" => 1.hour, "day" => 1.day, "week" => 1.week }.fetch(granularity)
    end

    def bucket_floor(granularity, time)
        case granularity
        when "hour" then time.beginning_of_hour
        when "week" then time.beginning_of_week
        else time.beginning_of_day
        end
    end

    # Number of buckets a granularity would produce for the range (no allocation).
    def bucket_count(granularity, from, to)
        case granularity
        when "hour" then ((to - from) / 1.hour).floor + 1
        when "week" then ((to.to_date - from.to_date).to_i / 7) + 1
        else (to.to_date - from.to_date).to_i + 1
        end
    end

    def default_granularity(from, to)
        return "hour" if bucket_count("hour", from, to) <= 48
        return "day"  if bucket_count("day", from, to) <= 92

        "week"
    end

    # Coarsen the requested granularity if it would produce too many buckets.
    def effective_granularity(requested, from, to)
        GRANULARITIES.each_with_index do |granularity, index|
            next if index < GRANULARITIES.index(requested)
            return [ granularity, granularity != requested ] if bucket_count(granularity, from, to) <= MAX_BUCKETS
        end

        [ "week", requested != "week" ]
    end

    def build_series(scope)
        trunc = BUCKET_SQL.fetch(@granularity)

        uniques_by_bucket = normalize_buckets(scope.group(trunc).distinct.count(:visitor_token))

        build_bucket_series { |key| { uniques: uniques_by_bucket.fetch(key, 0) } }
    end

    def build_bucket_series
        series = []
        cursor = bucket_floor(@granularity, @range_start)
        step   = bucket_step(@granularity)

        while cursor <= @range_end
            key = cursor.to_time.utc.to_i
            series << {
                start: cursor,
                label: bucket_label(cursor)
            }.merge(yield(key))
            cursor += step
        end

        series
    end

    # date_trunc may come back as Time or String depending on the adapter;
    # key everything by epoch seconds so lookups are stable.
    def normalize_buckets(rows)
        rows.each_with_object({}) do |(value, count), acc|
            next if value.nil?

            time = value.is_a?(String) ? Time.zone.parse(value) : value.to_time
            acc[time.utc.to_i] = count if time
        rescue ArgumentError, TypeError
            next
        end
    end

    def bucket_label(time)
        case @granularity
        when "hour" then time.strftime("%H:00")
        else time.strftime("%Y-%m-%d")
        end
    end

    def breakdown(scope, column, blank: "Unknown", limit: 8)
        scope.group(column).count
             .map { |value, count| [ value.presence || blank, count ] }
             .sort_by { |_, count| -count }
             .first(limit)
    end

end
