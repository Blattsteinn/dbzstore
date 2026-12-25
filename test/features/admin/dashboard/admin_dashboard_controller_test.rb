require "test_helper"

class AdminDashboardControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @admin = User.create!(email: "admin@example.com", password: "password123", admin: true)
    @user  = User.create!(email: "user@example.com", password: "password123")

    @product = Product.create!(title: "Dash Product", visibility: "live", game_name: "dokkan",
                               deliverables: "static", payment_type: "stripe")
    @variant = Variant.create!(product: @product, title: "Basic", price: 1000, stock: 5)
    @order = Order.create!(email: "buyer@example.com", status: "paid", contact_information: "discordname")
    @order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)
    @faq = Faq.create!(question: "Question?", answer: "Answer.")
    @discount = Discount.create!(code: "DASH10", amount: 10, percentage: 10, remaining: 5)
    @visit = Ahoy::Visit.create!(started_at: 1.hour.ago, visitor_token: "visitor-1", country: "Italy", os: "Android", landing_page: "/dokkan/products")
  end

  # ---------------------------------------------------------------
  # Auth — every dashboard action requires an admin
  # ---------------------------------------------------------------

  test "every dashboard action redirects unauthenticated visitors to sign in" do
    dashboard_paths.each do |path|
      get path
      assert_redirected_to new_user_session_path
    end
  end

  test "every dashboard action blocks non-admin users" do
    sign_in @user

    dashboard_paths.each do |path|
      get path
      assert_redirected_to root_path
      assert_equal "You must be an admin", flash[:alert]
    end
  end

  private

  def dashboard_paths
    [
      dashboard_url,
      dashboard_products_url,
      dashboard_orders_url,
      dashboard_order_url(@order),
      dashboard_faqs_url,
      dashboard_response_templates_url,
      dashboard_expenses_url,
      dashboard_analytics_url,
      dashboard_visitors_url,
      dashboard_product_views_url,
      dashboard_discounts_url
    ]
  end

  # ---------------------------------------------------------------
  # GET /dashboard (index)
  # ---------------------------------------------------------------

  test "admin can view the dashboard overview with last-7-days stats" do
    sign_in @admin
    get dashboard_url

    assert_response :ok
    assert_match /Last 7 days/, response.body
    assert_select ".ar-stat__label", text: "Revenue"
    assert_select ".ar-stat__label", text: "Orders"
    assert_select ".ar-stat__label", text: "Visitors"
    assert_select ".ar-stat__label", text: "Product views"
    assert_select ".ar-stat__value", text: "€10.00" # revenue: the in-window 1000-cent order
    assert_match /buyer@example\.com/, response.body
  end

  test "overview stats only cover the last 7 days" do
    old_order = Order.create!(email: "old@example.com", status: "paid", contact_information: "old",
                              created_at: 30.days.ago, updated_at: 30.days.ago)
    old_order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)

    sign_in @admin
    get dashboard_url

    assert_response :ok
    assert_select ".ar-stat__value", text: "€10.00" # only the in-window order's revenue
    refute_match /20\.0/, response.body  # the 30-day-old order is out of the window
  end

  # ---------------------------------------------------------------
  # GET /dashboard/productss (products_index)
  # ---------------------------------------------------------------

  test "admin can view dashboard products" do
    sign_in @admin
    get dashboard_products_url

    assert_response :ok
    assert_match /Dash Product/, response.body
  end

  test "admin can filter dashboard products by game" do
    sign_in @admin
    get dashboard_products_url, params: { game_name: "dokkan" }

    assert_response :ok
    assert_match /Dash Product/, response.body
  end

  test "dashboard products defaults to dokkan" do
    Product.create!(title: "Other Game Product", visibility: "live", game_name: "legends",
                    deliverables: "static", payment_type: "stripe")
    sign_in @admin
    get dashboard_products_url

    assert_response :ok
    assert_match /Dash Product/, response.body
    refute_match /Other Game Product/, response.body
  end

  test "dashboard products filter excludes other games" do
    Product.create!(title: "Other Game Product", visibility: "live", game_name: "legends",
                    deliverables: "static", payment_type: "stripe")
    sign_in @admin
    get dashboard_products_url, params: { game_name: "dokkan" }

    assert_response :ok
    assert_match /Dash Product/, response.body
    refute_match /Other Game Product/, response.body
  end

  # ---------------------------------------------------------------
  # GET /dashboard/orders (orders_index)
  # ---------------------------------------------------------------

  test "admin can view dashboard orders" do
    sign_in @admin
    get dashboard_orders_url

    assert_response :ok
    assert_match /Dash Product/, response.body
    assert_match /buyer@example\.com/, response.body
  end

  test "admin can filter dashboard orders by status" do
    pending = Order.create!(email: "pending@example.com", status: "pending")
    sign_in @admin
    get dashboard_orders_url, params: { status: [ "paid" ] }

    assert_response :ok
    assert_match /buyer@example\.com/, response.body
    refute_match /pending@example\.com/, response.body
  end

  # ---------------------------------------------------------------
  # GET /dashboard/orders/:id (order_show)
  # ---------------------------------------------------------------

  test "admin can view a single order" do
    sign_in @admin
    get dashboard_order_url(@order)

    assert_response :ok
    assert_match /Dash Product/, response.body
    assert_match /buyer@example\.com/, response.body
  end

  # ---------------------------------------------------------------
  # GET /dashboard/faq_index (faq_index)
  # ---------------------------------------------------------------

  test "admin can view dashboard faqs" do
    sign_in @admin
    get dashboard_faqs_url

    assert_response :ok
    assert_match /Question\?/, response.body
  end

  test "admin can view response templates with a copy button for each" do
    ResponseTemplate.create!(title: "Refund", text: "Hello,\n\nyour refund is on its way.")
    ResponseTemplate.create!(title: "Delay", text: "Sorry for the wait.")
    sign_in @admin
    get dashboard_response_templates_url

    assert_response :ok
    assert_equal %w[Delay Refund], css_select("a.ar-rowlink").map(&:text)
    assert_equal [ "Sorry for the wait.", "Hello,\n\nyour refund is on its way." ],
                 css_select("button[data-controller=clipboard]").map { |button| button["data-clipboard-text-value"] }
    assert_select ".ar-side__item[aria-current=page]", text: /Response templates/
  end

  test "admin sees expense totals per month and can filter by category" do
    travel_to Time.zone.local(2026, 12, 25, 12) do
      Expense.create!(name: "Railway", category: "hosting", amount: 2000, spent_on: "2026-12-01", monthly: true)
      RecurringExpense.create!(name: "Railway", category: "hosting", amount: 2100, day: 1)
      Expense.create!(name: "Accounts", category: "stock", amount: 18_000, spent_on: "2026-12-12")
      Expense.create!(name: "Domain", category: "other", amount: 1299, spent_on: "2026-11-30")
      Expense.create!(name: "Old", category: "other", amount: 500, spent_on: "2026-10-31")
      sign_in @admin
      get dashboard_expenses_url

      assert_response :ok
      assert_select ".ar-side__item[aria-current=page]", text: /Expenses/
      assert_equal %w[€200.00 €12.99 €21.00], css_select(".ar-stat__value").map(&:text)
      assert_equal %w[Accounts Railway Domain Old], css_select("a.ar-rowlink").map(&:text)
      assert_select "a[href=?]", export_expenses_path, text: "Export CSV"

      get dashboard_expenses_url(category: "stock")

      assert_equal %w[Accounts], css_select("a.ar-rowlink").map(&:text)
      assert_select ".ar-seg a[aria-current=true]", text: /Stock/
    end
  end

  test "the repeating tab lists what is added every month" do
    travel_to Time.zone.local(2026, 12, 25, 12) do
      RecurringExpense.create!(name: "Resend", category: "hosting", amount: 1850, day: 31)
      RecurringExpense.create!(name: "Railway", category: "hosting", amount: 2000, day: 1)
      sign_in @admin
      get dashboard_expenses_url(tab: "repeating")

      assert_response :ok
      assert_equal %w[Railway Resend], css_select("a.ar-rowlink").map(&:text)
      assert_select "td", text: "Monthly on the 31st"
      assert_equal [ "1 Jan 2027", "31 Dec 2026" ], css_select("td.ar-num").map(&:text)
      assert_select ".ar-pagehead__meta", text: /2 repeating expenses · €38\.50 a month/
    end
  end

  test "a marketing expense with a duration shows its orders and what is left after the cost" do
    travel_to Time.zone.local(2026, 11, 20, 12) do
      ads = Expense.create!(name: "Reddit ads", category: "marketing", amount: 1400, spent_on: "2026-11-01", ends_on: "2026-11-14")
      { "in@example.com" => "2026-11-14 22:00", "before@example.com" => "2026-10-20 10:00", "after@example.com" => "2026-11-15 00:00" }.each do |email, time|
        order = Order.create!(email: email, status: "paid", stripe_fee: 100, created_at: Time.zone.parse(time))
        order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 5000)
      end
      sign_in @admin
      get dashboard_expenses_url
      assert_select "tr[data-href=?]", dashboard_expense_path(ads), text: /1 Nov 2026 – 14 Nov 2026/

      get dashboard_expense_url(ads)

      assert_response :ok
      assert_select ".ar-side__item[aria-current=page]", text: /Expenses/
      assert_select ".ar-badge", text: "Ended"
      assert_equal %w[€14.00 1 €49.00 €35.00], css_select(".ar-stat__value").map(&:text)
      assert_select ".ar-stat__delta", text: "No change vs previous 14 days", count: 2
      assert_equal [ "in@example.com" ], css_select("tbody td.is-trunc:nth-child(2)").map(&:text)
    end
  end

  test "the marketing tab lists what each one brought in" do
    ads = Expense.create!(name: "Ads", category: "marketing", amount: 1400, spent_on: "2026-11-01", ends_on: "2026-11-14")
    overlap = Expense.create!(name: "Video", category: "marketing", amount: 6000, spent_on: "2026-11-14", ends_on: "2026-11-14")
    Expense.create!(name: "Quiet", category: "marketing", amount: 300, spent_on: "2026-10-01", ends_on: "2026-10-02")
    Expense.create!(name: "Poster", category: "marketing", amount: 500, spent_on: "2026-09-01")
    Expense.create!(name: "Railway", category: "hosting", amount: 2000, spent_on: "2026-11-02")
    { "2026-10-31 23:59:59" => "paid", "2026-11-01 00:00:00" => "paid", "2026-11-14 23:59:59" => "paid",
      "2026-11-15 00:00:00" => "paid", "2026-11-14 12:00" => "pending" }.each do |time, status|
      order = Order.create!(email: "a@example.com", status: status, stripe_fee: 100, created_at: Time.zone.parse(time))
      2.times { order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2500) }
    end
    Order.create!(email: "empty@example.com", status: "paid", created_at: Time.zone.parse("2026-11-05"))
    sign_in @admin
    get dashboard_expenses_url(tab: "marketing")

    assert_response :ok
    rows = css_select("tbody tr").map { |row| row.css("td.is-num").map(&:text) }
    assert_equal %w[Video Ads Quiet Poster], css_select("a.ar-rowlink").map(&:text)
    assert_equal [ %w[€60.00 1 €49.00 -€11.00], %w[€14.00 3 €98.00 €84.00], %w[€3.00 0 €0.00 -€3.00], %w[€5.00 — — —] ], rows
    assert_select ".ar-pagehead__meta", text: /4 expenses · €82\.00/
    assert_select ".ar-tabs a[aria-current=page]", text: "Marketing"

    [ ads, overlap ].zip([ 3, 1 ]).each { |expense, count| assert_equal count, expense.orders.count }
  end

  test "a marketing expense that hasn't started, and one without a duration" do
    later = Expense.create!(name: "Ads", category: "marketing", amount: 1400, spent_on: Date.current + 3, ends_on: Date.current + 5)
    plain = Expense.create!(name: "Poster", category: "marketing", amount: 1400, spent_on: Date.current)
    sign_in @admin

    get dashboard_expense_url(later)
    assert_response :ok
    assert_select ".ar-badge", text: "Not started"
    assert_select ".ar-empty h3", text: "No paid orders in this period"

    get dashboard_expense_url(plain)
    assert_response :not_found
  end

  test "expenses show an empty state" do
    sign_in @admin
    get dashboard_expenses_url

    assert_response :ok
    assert_select ".ar-empty h3", text: "No expenses here yet"
    assert_select "a[href=?]", export_expenses_path, count: 0

    get dashboard_expenses_url(tab: "repeating")
    assert_select ".ar-empty h3", text: "Nothing repeats yet"

    get dashboard_expenses_url(tab: "marketing")
    assert_select ".ar-empty h3", text: "No marketing yet"
  end

  test "response templates show an empty state" do
    sign_in @admin
    get dashboard_response_templates_url

    assert_response :ok
    assert_select ".ar-empty h3", text: "No templates yet"
  end

  # ---------------------------------------------------------------
  # GET /dashboard/analytics (merged visitors + product views + sales)
  # ---------------------------------------------------------------

  test "admin can view the merged analytics page" do
    Ahoy::Event.create!(visit: @visit, name: "Viewed product", time: 1.hour.ago,
                        properties: { "product" => @product.id, "title" => @product.title, "game" => @product.game_name })
    Ahoy::Visit.create!(started_at: 1.day.ago, visitor_token: "yesterday")
    sign_in @admin

    # Defaults to the Traffic tab.
    get dashboard_analytics_url
    assert_response :ok
    assert_match /Unique visitors over time/, response.body
    assert_match /Unique visitors: 1/, response.body
    assert_includes response.body, Date.current.strftime("%Y-%m-%d")
    refute_includes response.body, "9.9.9.9"
    refute_includes response.body, '<span class="stat-label">Visits</span>'
    refute_includes response.body, "Visits / Visitor"

    old_order = Order.create!(email: "old-buyer@example.com", status: "paid", contact_information: "old",
                              created_at: 8.days.ago)
    old_order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 9900)
    get dashboard_analytics_url, params: { section: "sales" }
    assert_response :ok
    assert_match /Sales over time/, response.body
    assert_match /Sales: 1/, response.body
    assert_match /Revenue: €10\.00/, response.body
    assert_includes response.body, (Date.current - 6.days).strftime("%Y-%m-%d")
    refute_includes response.body, "99.0"
    assert_match /Revenue by product/, response.body
    refute_match /Unique visitors over time/, response.body
    assert_match /data-chart-tooltip/, response.body

    get dashboard_analytics_url, params: { section: "product_views" }
    assert_response :ok
    assert_match /Most viewed products/, response.body
  end

  test "legacy visitors url redirects to the merged analytics page" do
    sign_in @admin
    get dashboard_visitors_url

    assert_redirected_to dashboard_analytics_url
  end

  test "legacy product views url redirects to the merged analytics page" do
    sign_in @admin
    get dashboard_product_views_url

    assert_redirected_to dashboard_analytics_url
  end

  # ---------------------------------------------------------------
  # GET /dashboard/discount_index (discount_index)
  # ---------------------------------------------------------------

  test "admin can view dashboard discounts" do
    sign_in @admin
    get dashboard_discounts_url

    assert_response :ok
    assert_match /DASH10/, response.body
  end
  # ---------------------------------------------------------------
  # Filters, search and paging
  # ---------------------------------------------------------------

  test "overview accepts a period and ignores an unknown one" do
    sign_in @admin

    get dashboard_url(period: "30d")
    assert_response :ok
    get dashboard_url(period: "12m")
    assert_response :ok
    get dashboard_url(period: "forever")
    assert_response :ok
  end

  test "orders can be searched by email, order id and contact handle" do
    other = Order.create!(email: "someone-else@example.com", status: "paid", contact_information: "insta")
    sign_in @admin

    { "BUYER@example" => @order, @order.public_id.downcase => @order, "discordna" => @order, "insta" => other }.each do |term, found|
      get dashboard_orders_url(q: term)

      assert_response :ok
      assert_select "tr[data-href=?]", dashboard_order_path(found)
      assert_select "tr[data-href]", 1
    end

    # LIKE wildcards in the search box are taken literally.
    get dashboard_orders_url(q: "%")
    assert_select "tr[data-href]", 0
  end

  test "the orders list is paged, with gaps once there are many pages" do
    now = Time.current
    Order.insert_all(200.times.map { |i|
      { email: "bulk#{i}@example.com", status: "paid", public_id: format("BULK%016d", i), created_at: now, updated_at: now }
    })
    sign_in @admin

    get dashboard_orders_url
    assert_response :ok
    assert_select "tr[data-href]", 25
    assert_select ".ar-pager", text: /Showing\s*1–25\s*of\s*201/
    assert_select ".ar-pager__gap"
    assert_select ".ar-pager__page[aria-disabled=true][aria-label='Previous page']"
    assert_select "a.ar-pager__page[aria-label='Next page']"

    get dashboard_orders_url(page: 5)
    assert_response :ok
    assert_select ".ar-pager__page[aria-current=page]", text: "5"
    assert_select "a.ar-pager__page[aria-label='Previous page']"
    assert_select ".ar-pager__gap", 2

    get dashboard_orders_url(page: 9)
    assert_select "tr[data-href]", 1
    assert_select ".ar-pager__page[aria-disabled=true][aria-label='Next page']"
  end

  test "products can be listed for all games, searched and filtered by visibility" do
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    hidden = Product.create!(title: "Hidden Legends Account", visibility: "hidden", game_name: "legends",
                             deliverables: "static", payment_type: "stripe")
    sign_in @admin

    get dashboard_products_url(game_name: "")
    assert_response :ok
    assert_includes response.body, "Dash Product"
    assert_includes response.body, "Hidden Legends Account"

    get dashboard_products_url(game_name: "", q: "legends acc")
    assert_includes response.body, "Hidden Legends Account"
    assert_not_includes response.body, "Dash Product"

    get dashboard_products_url(game_name: "", visibility: "hidden")
    assert_select "tr[data-href=?]", edit_product_path(hidden)
    assert_select "tr[data-href=?]", edit_product_path(@product), 0

    # An unknown visibility is ignored.
    get dashboard_products_url(game_name: "", visibility: "nonsense")
    assert_includes response.body, "Dash Product"
  end

  test "reorder mode lists the whole game regardless of search or visibility" do
    hidden = Product.create!(title: "Hidden one", visibility: "hidden", game_name: "dokkan",
                             deliverables: "static", payment_type: "stripe")
    sign_in @admin

    get dashboard_products_url(game_name: "dokkan", reorder: 1, q: "nothing matches", visibility: "live")

    assert_response :ok
    assert_select "input[name=?]", "priorities[#{@product.id}]"
    assert_select "input[name=?]", "priorities[#{hidden.id}]"
  end

  test "the tags tab lists one game's tags or every game's" do
    dokkan = Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    legends = Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    Tag.create!(game: dokkan, name: "14,000 stones")
    Tag.create!(game: legends, name: "10 LRs")
    sign_in @admin

    get dashboard_products_url(tab: "tags", game_name: "dokkan")
    assert_response :ok
    assert_includes response.body, "14,000 stones"
    assert_not_includes response.body, "10 LRs"

    get dashboard_products_url(tab: "tags", game_name: "")
    assert_response :ok
    assert_includes response.body, "14,000 stones"
    assert_includes response.body, "10 LRs"
  end

  # ---------------------------------------------------------------
  # Analytics: ranges and granularity
  # ---------------------------------------------------------------

  test "analytics traffic copes with every range and granularity" do
    Ahoy::Visit.create!(started_at: 40.days.ago, visitor_token: "old-1", country: "Germany")
    Ahoy::Visit.create!(started_at: 200.days.ago, visitor_token: "old-2")
    sign_in @admin
    today = Date.current

    ranges = [
      { granularity: "week", start_date: today - 60, end_date: today },   # explicit weeks
      { start_date: today - 300, end_date: today },                       # long range → weeks by default
      { start_date: today - 60, end_date: today },                        # medium range → days
      { granularity: "hour", start_date: today - 300, end_date: today },  # too many hours → coarsened
      { granularity: "day", start_date: today - 2, end_date: today },
      { start_date: today, end_date: today - 10 },                        # reversed
      { start_date: today - 2000, end_date: today },                      # longer than the maximum
      { start_date: "not-a-date", end_date: "2026-99-99" },               # unparseable
      { start_date: today - 5, end_date: today - 4 }                      # nothing recorded
    ]
    ranges.each do |query|
      get dashboard_analytics_url(query.merge(section: "traffic"))

      assert_response :ok, "analytics failed for #{query.inspect}"
      assert_match(/Unique visitors/, response.body)
    end
  end

  test "analytics clamps a range to one year and puts reversed dates in order" do
    sign_in @admin
    today = Date.current

    get dashboard_analytics_url(section: "traffic", start_date: today - 2000, end_date: today)
    assert_select "input[name=start_date][value=?]", (today - 366).to_s

    get dashboard_analytics_url(section: "traffic", start_date: today, end_date: today - 10)
    assert_select "input[name=start_date][value=?]", (today - 10).to_s
    assert_select "input[name=end_date][value=?]", today.to_s
  end

  test "analytics sales covers short and long ranges, and an empty one" do
    old = Order.create!(email: "old@example.com", status: "paid", created_at: 100.days.ago)
    old.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2500)
    sign_in @admin
    today = Date.current

    get dashboard_analytics_url(section: "sales")
    assert_response :ok
    assert_includes response.body, "Dash Product"

    get dashboard_analytics_url(section: "sales", start_date: today - 200, end_date: today)
    assert_response :ok
    assert_includes response.body, "€35.00"

    get dashboard_analytics_url(section: "sales", granularity: "week", start_date: today - 200, end_date: today)
    assert_response :ok

    get dashboard_analytics_url(section: "sales", start_date: today - 400, end_date: today - 390)
    assert_response :ok
    assert_includes response.body, "No sales in this range"
    assert_not_includes response.body, "Dash Product"
  end

  test "revenue is after Stripe fees, counting an order's fee once" do
    order = Order.create!(email: "fees@example.com", status: "paid", stripe_fee: 100)
    2.times { order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2000) }
    Order.create!(email: "waiting@example.com", status: "paid", stripe_session_id: "cs_waiting")
    sign_in @admin
    breakdown = "Revenue: €49.00\nBefore fees: €50.00\nStripe fees: €1.00\nFee not known yet: 1 order"

    get dashboard_url
    assert_select ".ar-stat__value", text: "€49.00"
    assert_equal breakdown, css_select(".ar-stat--tip").first["data-chart-tooltip"]

    get dashboard_analytics_url(section: "sales")
    assert_equal breakdown, css_select(".ar-stat--tip").first["data-chart-tooltip"]
    assert_select "tbody td.is-ink", text: "€49.00"
    assert_equal breakdown, css_select("tfoot td[title]").first["title"]
    assert_includes css_select("rect[data-chart-tooltip]").map { |bar| bar["data-chart-tooltip"] }.join, "Stripe fees: €1.00"
  end

  test "revenue is also after additional costs, counting an order's cost once" do
    order = Order.create!(email: "costs@example.com", status: "paid", stripe_fee: 100, additional_cost: 1500)
    2.times { order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2000) }
    Order.create!(email: "refunded@example.com", status: "refunded", additional_cost: 900)
         .order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2000)
    ads = Expense.create!(name: "Ads", category: "marketing", amount: 400, spent_on: Date.current, ends_on: Date.current)
    sign_in @admin
    costs = "Stripe fees: €1.00\nAdditional costs: €15.00"
    breakdown = "Revenue: €34.00\nBefore fees and costs: €50.00\n#{costs}"

    get dashboard_url
    assert_equal breakdown, css_select(".ar-stat--tip").first["data-chart-tooltip"]

    get dashboard_analytics_url(section: "sales")
    assert_equal breakdown, css_select(".ar-stat--tip").first["data-chart-tooltip"]
    assert_equal breakdown, css_select("tbody td.is-ink[title]").first["title"]
    assert_includes css_select("rect[data-chart-tooltip]").map { |bar| bar["data-chart-tooltip"] }.join, costs

    get dashboard_expense_url(ads)
    assert_includes css_select(".ar-stat--tip").first["data-chart-tooltip"], costs
    get dashboard_expenses_url(tab: "marketing")
    assert_includes css_select("tbody td[title]").map { |cell| cell["title"] }.join, costs
  end

  test "an order that cost more than it earned still draws the charts" do
    order = Order.create!(email: "loss@example.com", status: "paid", stripe_fee: 100, additional_cost: 9000, created_at: 1.day.ago)
    order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2000)
    sign_in @admin

    get dashboard_url
    assert_response :ok
    assert_select ".ar-stat__value", text: "-€61.00"
    get dashboard_analytics_url(section: "sales")
    assert_response :ok
    assert_select ".ar-stat__value", text: "-€61.00"
  end

  test "orders can be narrowed to one game, together with the status and search" do
    Order.destroy_all
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    other = Product.create!(title: "Legends one", game_name: "legends", visibility: "live", deliverables: "static", payment_type: "single_payment")
    variant = Variant.create!(product: other, title: "Android", price: 1000, stock: 1)
    { "a@example.com" => "paid", "b@example.com" => "refunded" }.each do |email, status|
      order = Order.create!(email: email, status: status)
      2.times { order.order_items.create!(product: other, variant: variant, quantity: 1, price: 1000) }
    end
    Order.create!(email: "dokkan@example.com", status: "paid").order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)
    sign_in @admin
    customers = -> { css_select("tbody td.is-trunc .is-primary").map(&:text) }

    get dashboard_orders_url(game_name: "legends")
    assert_equal %w[b@example.com a@example.com], customers.call
    assert_equal %w[2 0 1 1], css_select(".ar-seg .count").map(&:text)
    assert_select "select[name=game_name] option[selected]", text: "Dragon Ball Legends"
    assert_select ".ar-seg a[href=?]", dashboard_orders_path(status: "paid", game_name: "legends")

    get dashboard_orders_url(game_name: "legends", status: "paid", q: "example")
    assert_equal %w[a@example.com], customers.call

    get dashboard_orders_url(game_name: "")
    assert_equal 3, customers.call.size

    get dashboard_orders_url(game_name: "gone")
    assert_select "a", text: "Clear filters"
  end

  test "the order page has a field for the additional cost" do
    order = Order.create!(email: "costs@example.com", status: "paid", additional_cost: 1250)
    sign_in @admin
    get dashboard_order_url(order)

    assert_select "input[name='order[additional_cost_euros]'][value='12.50']"
    assert_select ".ar-btn--primary", count: 1
  end

  test "the copied order row has the total after the fee and costs next to the total, blank until it is known" do
    known = Order.create!(email: "known@example.com", status: "paid", contact_information: "handle", stripe_fee: 55, additional_cost: 300)
    known.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)
    unknown = Order.create!(email: "waiting@example.com", status: "paid", contact_information: "handle")
    unknown.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)
    sign_in @admin

    { known => "€6.45", unknown => "" }.each do |order, net|
      get dashboard_order_url(order)
      row = css_select("button[data-clipboard-text-value*='@example.com']").first["data-clipboard-text-value"]
      cells = row.split("\t", -1)

      assert_equal [ "€10.00", net, order.created_at.strftime("%Y-%m-%d"), "handle" ], cells[5..]
      get dashboard_orders_url(q: order.email)
      assert_equal row, css_select("button[aria-label='Copy row for Excel']").first["data-clipboard-text-value"]
    end
    assert_select "td", text: "€6.45", count: 0
  end

  test "analytics sales still counts a product that was deleted" do
    @product.destroy
    sign_in @admin

    get dashboard_analytics_url(section: "sales")

    assert_response :ok
    assert_includes response.body, "€10.00"
  end

  test "analytics product views lists events, including ones without a product" do
    Ahoy::Event.create!(visit: @visit, name: "Viewed product", time: 1.hour.ago,
                        properties: { "product" => @product.id, "title" => @product.title, "game" => "dokkan" })
    Ahoy::Event.create!(visit: @visit, name: "Viewed product", time: 2.hours.ago, properties: { "product" => 999_999, "title" => "Gone" })
    Ahoy::Event.create!(visit: @visit, name: "Viewed product", time: 3.hours.ago, properties: nil)
    sign_in @admin

    get dashboard_analytics_url(section: "product_views")

    assert_response :ok
    assert_includes response.body, "Dash Product"
  end

  test "analytics traffic and product views say so when the range is empty" do
    sign_in @admin
    range = { start_date: Date.current - 300, end_date: Date.current - 290 }

    get dashboard_analytics_url(range.merge(section: "traffic"))
    assert_includes response.body, "No visits in this range"

    get dashboard_analytics_url(range.merge(section: "product_views"))
    assert_includes response.body, "No product views in this range"
  end

  test "an unknown analytics section falls back to traffic" do
    sign_in @admin

    get dashboard_analytics_url(section: "nonsense")

    assert_response :ok
    assert_match(/Unique visitors over time/, response.body)
  end
  test "analytics draws a chart for a range that fits in one bucket" do
    sign_in @admin
    today = Date.current

    get dashboard_analytics_url(section: "traffic", granularity: "week", start_date: today, end_date: today)
    assert_response :ok
    assert_select "svg.ar-chart"

    get dashboard_analytics_url(section: "sales", start_date: today, end_date: today)
    assert_response :ok
    assert_select "svg.ar-chart"
  end
end
