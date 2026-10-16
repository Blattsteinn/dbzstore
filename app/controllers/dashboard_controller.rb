class DashboardController < ApplicationController
    before_action :authenticate_admin!
    before_action :set_open_support #<-- dont remember implementing this

    CACHE_KEYS = %w[
      dashboard_revenue dashboard_total_orders dashboard_paid_orders
      dashboard_pending_orders dashboard_product_views
      dashboard_product_views_today dashboard_unique_visitors_week
    ].freeze

    # Order statuses that represent a completed sale (money actually earned).
    # Deliberately excludes pending / cancelled / refunded.
    SOLD_STATUSES = %w[paid processing delivered].freeze

    def self.invalidate_stats!
      # delete_multi normalizes keys with map!, so pass a mutable copy.
      Rails.cache.delete_multi(CACHE_KEYS.dup)
    end

    STATS_WINDOW = 7 # days, ending today

    def index
        # The overview reports the last seven days as of today, not all-time totals.
        @window_start = (STATS_WINDOW - 1).days.ago.beginning_of_day
        @window_end   = Time.current.end_of_day
        window = @window_start..@window_end

        @revenue = Rails.cache.fetch("dashboard_revenue", expires_in: 5.minutes) do
            Order.where(status: "paid", created_at: window).joins(:order_items)
                .sum("order_items.price * order_items.quantity")
        end

        @total_orders    = Rails.cache.fetch("dashboard_total_orders", expires_in: 5.minutes) { Order.where(created_at: window).count }
        @paid_orders     = Rails.cache.fetch("dashboard_paid_orders", expires_in: 5.minutes) { Order.where(status: "paid", created_at: window).count }
        @pending_orders  = Rails.cache.fetch("dashboard_pending_orders", expires_in: 5.minutes) { Order.where(status: "pending").count }
        @recent_orders   = Order.order(created_at: :desc).limit(8)

        # Ahoy
        @product_views        = Rails.cache.fetch("dashboard_product_views", expires_in: 5.minutes) { Ahoy::Event.where(name: "Viewed product").where(time: window).count }
        @product_views_today  = Rails.cache.fetch("dashboard_product_views_today", expires_in: 5.minutes) { Ahoy::Event.where(name: "Viewed product").where(time: Time.current.all_day).count }
        @unique_visitors_week = Rails.cache.fetch("dashboard_unique_visitors_week", expires_in: 5.minutes) { Ahoy::Visit.where(started_at: window).distinct.count(:visitor_token) }
    end

    def products_index
        # Default to dokkan when opening the page without an explicit filter;
        # an explicit blank (the "Reset"/"All games" link) shows every game.
        @game_name = params.key?(:game_name) ? params[:game_name].presence : "dokkan"
        @products = Product.includes(:variants).all
        @products = @products.where(game_name: @game_name) if @game_name.present?
        @products = @products.order(:priority)
        @tags = Tag.includes(:game, :product_tags).order(:name)
        @tags = @tags.for_game_name(@game_name) if @game_name.present?
        render "dashboard/product/products_index"
    end

    def orders_index
        scope = Order.includes(order_items: [:product, :variant]).order(created_at: :desc)
        scope = scope.where(status: params[:status]) if params[:status].present?
        @pagy, @orders = pagy(:offset, scope, limit: 25)
        render "dashboard/order/orders_index"
    end

    def order_show
        @order = Order.includes(order_items: [:product, :variant]).find(params[:id])
        render "dashboard/order/order_show"
    end

    def feedback_index
        @pagy, @feedbacks = pagy(:offset, Feedback.order(created_at: :desc), limit: 25)
        render "dashboard/feedback/feedback_index"
    end

    def feedback_show
        @feedback = Feedback.includes(:order).find(params[:id])
        render "dashboard/feedback/feedback_show"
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

    GRANULARITIES = %w[hour day week].freeze
    SECTIONS      = %w[traffic sales product_views].freeze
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
        @discounts = Discount.all
        render "dashboard/discount/discount_index"
    end

    private

    def set_open_support
        @open_support = SupportMessage.where(status: "open").count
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

        @top_referrers = breakdown(visits, :referring_domain, blank: "Direct")
        @top_browsers  = breakdown(visits, :browser)
        @top_devices   = breakdown(visits, :device_type)
        @top_os        = breakdown(visits, :os)
        @top_countries = breakdown(visits, :country)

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
                "SUM(COALESCE(order_items.price, 0) * order_items.quantity) AS revenue_cents"
            )
            .order(Arel.sql("revenue_cents DESC"))
            .to_a

        sales_by_bucket = items.group(SALES_BUCKET_SQL.fetch(@granularity))
            .pluck(
                SALES_BUCKET_SQL.fetch(@granularity),
                Arel.sql("COUNT(DISTINCT orders.id)"),
                Arel.sql("COALESCE(SUM(order_items.price * order_items.quantity), 0)")
            )
            .each_with_object({}) do |(time, count, revenue), buckets|
                bucket_time = time.is_a?(String) ? Time.zone.parse(time) : time.to_time
                buckets[bucket_time.utc.to_i] = { sales: count, revenue_cents: revenue } if bucket_time
            end

        @sales_series = build_bucket_series do |key|
            sales_by_bucket.fetch(key, { sales: 0, revenue_cents: 0 })
        end
        @total_revenue_cents = @sales.sum { |row| row.revenue_cents.to_i }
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
