require "test_helper"

class DashboardQueryAuditTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @admin = User.create!(email: "audit-admin@example.com", password: "password", admin: true)
    sign_in @admin

    # Representative data for each dashboard page
    products = 12.times.map do |i|
      Product.create!(
        title: "Audit Product #{i}", visibility: "live", game_name: "dokkan",
        deliverables: "static", payment_type: "stripe"
      ).tap do |p|
        2.times { |j| Variant.create!(product: p, title: "V#{j}", price: 5000 + i * 100, stock: 10) }
      end
    end
    @product = products.first
    @variant = @product.variants.first
    15.times do |i|
      order = Order.create!(email: "buyer#{i}@example.com", status: %w[pending paid paid refunded].sample, contact_information: "d#{i}")
      order.order_items.create!(product: products.sample, variant: products.sample.variants.sample, price: 7199, quantity: 1)
    end
    @order = Order.first
    @orphan_order = Order.create!(email: "orphan@example.com", status: "pending", contact_information: "x")
    orphan_item = @orphan_order.order_items.create!(product: @product, variant: @variant, price: 599, quantity: 1)
    # Simulate dependent: :nullify after product/variant deletion (bypasses belongs_to validation)
    orphan_item.update_columns(product_id: nil, variant_id: nil)
    Discount.create!(code: "AUDIT", amount: 5, percentage: 10, remaining: 5)
    Faq.create!(question: "Q", answer: "A")
    15.times { |i| ResponseTemplate.create!(title: "T#{i}", text: "A") }
    15.times { |i| Expense.create!(name: "E#{i}", category: "other", amount: 100, spent_on: Date.current) }
    @campaign = 15.times.map { |i| Expense.create!(name: "Ads #{i}", category: "marketing", amount: 100, spent_on: Date.current, ends_on: Date.current) }.last
    15.times { |i| RecurringExpense.create!(name: "R#{i}", category: "other", amount: 100, day: 1) }
    25.times do |i|
      v = Ahoy::Visit.create!(started_at: i.hours.ago, visitor_token: "tok#{i}", country: "Italy", os: "Linux", landing_page: "/dokkan/products")
      Ahoy::Event.create!(visit: v, name: "Viewed products", time: i.hours.ago, properties: {})
    end
    Ahoy::Event.create!(visit: Ahoy::Visit.first, name: "Viewed product", time: 1.hour.ago,
                        properties: { product: @product.id, title: @product.title, game: "dokkan" })
  end

  test "dashboard pages stay within bounded query counts (no N+1)" do
    # Page => max allowed SQL queries. Baselines are ~4-18 (the merged Analytics
    # page's traffic tab is the heaviest); an N+1 with the setup data below adds
    # ~15-25 queries and blows past the ceiling.
    #
    # Note: /dashboard/visitors and /dashboard/product_views now redirect to
    # /dashboard/analytics, so the analytics tabs are audited instead.
    ceilings = {
      # The overview's stat cards (totals, previous period, sparklines) are ~14 queries.
      "overview"       => ["/dashboard", 28],
      "orders_index"   => ["/dashboard/orders", 20],
      "order_show"     => ["/dashboard/orders/#{@order.id}", 12],
      "order_orphan"   => ["/dashboard/orders/#{@orphan_order.id}", 10],
      "products"       => ["/dashboard/productss", 12],
      "analytics_traffic"       => ["/dashboard/analytics", 24],
      "analytics_product_views" => ["/dashboard/analytics?section=product_views", 13],
      "analytics_sales"         => ["/dashboard/analytics?section=sales", 12],
      "analytics_ai_export"     => ["/dashboard/analytics?section=ai_export", 8],
      "ai_export"      => ["/ai_export", 30],
      "discounts"      => ["/dashboard/discount_index", 12],
      "faqs"           => ["/dashboard/faq_index", 12],
      "response_templates" => ["/dashboard/response_templates", 12],
      "expenses"       => ["/dashboard/expenses", 12],
      "expense_show"   => ["/dashboard/expenses/#{@campaign.id}", 16],
      "expenses_marketing" => ["/dashboard/expenses?tab=marketing", 12],
      "expenses_repeating" => ["/dashboard/expenses?tab=repeating", 12]
    }

    ceilings.each do |label, (path, ceiling)|
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        get path
        assert_response :success, "#{label} failed: #{response.status}"
      end
      assert queries.size <= ceiling,
             "#{label} (#{path}) made #{queries.size} SQL queries (ceiling #{ceiling}) — possible N+1"
    end
  end
end
