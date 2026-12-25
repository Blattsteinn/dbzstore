require "test_helper"

class AiExportsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    Game.create!(name: "dokkan", official_name: "DBZ Dokkan Battle")
    @product = Product.create!(title: "Alpha", game_name: "dokkan", visibility: "live", deliverables: "serial", payment_type: "single_payment")
    @variant = Variant.create!(product: @product, title: "Android", price: 3999, stock: 1)
    @admin = User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  def order(email, time, status: "paid", **attributes)
    Order.create!(email: email, status: status, created_at: Time.zone.parse(time), **attributes).tap do |order|
      order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 2000)
    end
  end

  def export
    sign_in @admin
    get ai_export_url
    assert_response :ok
    JSON.parse(response.body)
  end

  def rows(data, table)
    data.fetch(table).then { |content| content["rows"].map { |row| content["columns"].zip(row).to_h } }
  end

  test "only the admin can download it" do
    get ai_export_url
    assert_redirected_to new_user_session_path

    sign_in User.create!(email: "user@example.com", password: "password123")
    get ai_export_url
    assert_redirected_to root_path
  end

  test "nothing that identifies a customer or unlocks something is in the file" do
    single_use = Discount.create!(code: "SECRETONCE", amount: 1, remaining: 1, percentage: 20)
    Discount.create!(code: "SUMMER20", amount: 50, remaining: 40, percentage: 20)
    bought = order("private@customer.test", "2026-11-05", contact_information: "discord#1234", discount: single_use, stripe_session_id: "cs_secret")
    @variant.serials.create!(code: "SERIAL-SECRET", available: false, order_item: bought.order_items.first)
    visit = Ahoy::Visit.create!(visit_token: "visit-secret", visitor_token: "visitor-secret", started_at: Time.current,
                                landing_page: "/orders/#{bought.public_id}/cancel")
    Ahoy::Visit.create!(started_at: Time.current, landing_page: "/rails/active_storage/signed-secret/file.webp")
    Ahoy::Event.create!(visit: visit, name: "Viewed product", time: Time.current, properties: { product: @product.id, title: "event-secret", game: "dokkan" })
    data = export

    [ "private@customer.test", "discord#1234", bought.public_id, "cs_secret", "SERIAL-SECRET", "SECRETONCE",
      "visit-secret", "visitor-secret", "signed-secret", "event-secret", @admin.email ].each do |secret|
      assert_not_includes response.body, secret
    end
    assert_equal [ nil, "SUMMER20" ], rows(data, "discounts").map { |row| row["code"] }
    assert_equal %w[other other], rows(data, "visits").map { |row| row["landing_page"] }
  end

  test "repeat customers and visitors share a number" do
    order("a@example.com", "2026-11-01")
    order("b@example.com", "2026-11-02")
    order(" A@example.com", "2026-11-03")
    [ "x", "y", "x" ].each_with_index { |token, i| Ahoy::Visit.create!(visitor_token: token, started_at: Time.zone.parse("2026-11-0#{i + 1}"), landing_page: "/dokkan/products") }
    data = export

    assert_equal [ 1, 2, 1 ], rows(data, "orders").map { |row| row["customer"] }
    assert_equal [ 1, 2, 1 ], rows(data, "visits").map { |row| row["visitor"] }
    assert_equal [ "/dokkan/products" ], rows(data, "visits").map { |row| row["landing_page"] }.uniq
  end

  test "the monthly summary adds up sales, fees, additional costs and expenses" do
    order("a@example.com", "2026-10-31 23:59", stripe_fee: 55, additional_cost: 750)
    order("a@example.com", "2026-11-01 00:00", stripe_fee: 60)
    order("b@example.com", "2026-11-20", status: "refunded", stripe_fee: 60)
    Expense.create!(name: "Ads", category: "marketing", amount: 500, spent_on: "2026-11-01", ends_on: "2026-11-14")
    Expense.create!(name: "Domain", category: "other", amount: 1299, spent_on: "2026-12-01")
    RecurringExpense.create!(name: "Railway", category: "hosting", amount: 499, day: 20)
    data = export

    assert_equal [ [ "2026-10", 1, 20.0, 0.55, 7.5, 11.95, 0.0, 11.95, 0, 0 ],
                   [ "2026-11", 1, 20.0, 0.6, 0.0, 19.4, 5.0, 14.4, 0, 0 ],
                   [ "2026-12", 0, 0.0, 0.0, 0.0, 0.0, 12.99, -12.99, 0, 0 ] ], data["monthly_summary"]["rows"]
    assert_equal({ "date" => "2026-11-01", "runs_until" => "2026-11-14", "amount" => 5.0 }, rows(data, "expenses").first.slice("date", "runs_until", "amount"))
    assert_equal 4.99, rows(data, "recurring_expenses").first["amount"]
    assert_equal [ 20.0, 0.55, 7.5 ], rows(data, "orders").first.values_at("total", "stripe_fee", "additional_cost")
  end

  test "every table is explained, and an empty shop still exports" do
    [ OrderItem, Order, Variant, Product, Game ].each(&:delete_all)
    data = export

    assert_equal data.keys - [ "readme" ], data["readme"]["tables"].keys
    assert_empty data.except("readme").values.flat_map { |table| table["rows"] }
    assert_includes response.headers["Content-Disposition"], "account-rift-for-ai-#{Date.current}.json"
  end

  test "the analytics tab offers the file and a prompt" do
    sign_in @admin
    get dashboard_analytics_url(section: "ai_export")

    assert_response :ok
    assert_select ".ar-tabs a[aria-current=page]", text: "AI export"
    assert_select "a[href=?]", ai_export_path, text: "Download file"
    assert_equal AiExport::PROMPT, css_select("button[data-controller=clipboard]").first["data-clipboard-text-value"]
    assert_select "input[name=start_date]", count: 0
  end

  test "products carry their current sale and variants keep the full price" do
    @product.update!(sale_percentage: 30, sale_ends_on: "2026-12-31")
    data = export

    assert_equal [ 30 ], rows(data, "products").map { |row| row["sale_percentage"] }
    assert_equal [ "2026-12-31" ], rows(data, "products").map { |row| row["sale_ends_on"] }
    assert_equal [ 39.99 ], rows(data, "variants").map { |row| row["price"] }
  end
end
