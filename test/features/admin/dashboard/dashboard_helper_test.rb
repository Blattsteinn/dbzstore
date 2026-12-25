require "test_helper"

class DashboardHelperTest < ActionView::TestCase
  test "excel_cell leaves ordinary values alone" do
    assert_equal "buyer@example.com", excel_cell("buyer@example.com")
    assert_equal "€12.50", excel_cell("€12.50")
    assert_equal "2026-11-13", excel_cell("2026-11-13")
    assert_equal "", excel_cell(nil)
  end

  test "excel_cell defuses values a spreadsheet would run as a formula" do
    assert_equal "'=cmd|' /C calc'!A0@example.com", excel_cell("=cmd|' /C calc'!A0@example.com")
    assert_equal "'+1@example.com", excel_cell("+1@example.com")
    assert_equal "'-1@example.com", excel_cell("-1@example.com")
    assert_equal "'@handle", excel_cell("@handle")
  end

  test "excel_cell keeps a negative amount as a number, but nothing that only starts like one" do
    assert_equal "-€1,261.00", excel_cell(ar_money(-126_100))
    assert_equal "'-€1.00+cmd", excel_cell("-€1.00+cmd")
  end

  test "excel_cell removes tabs and newlines, also in front of a formula" do
    assert_equal "a b c", excel_cell("a\tb\r\nc")
    assert_equal "'=1+1", excel_cell("\t=1+1")
  end

  test "excel_row joins the cells with tabs" do
    assert_equal "ID1\t'=evil@example.com\t", excel_row(["ID1", "=evil@example.com", nil])
  end
  test "ar_money_range shows a dash, one price or a range" do
    assert_equal "—", ar_money_range([nil])
    assert_equal "€5.99", ar_money_range([599, 599, nil])
    assert_equal "€5.99–€89.99", ar_money_range([8999, 599])
  end

  test "date helpers format a time and show a dash for nothing" do
    time = Time.zone.local(2026, 9, 30, 6, 15)

    assert_equal "30 Sep 2026, 06:15", ar_datetime(time)
    assert_equal "30 Sep 2026", ar_date(time)
    assert_equal ["—", "—", "—"], [ar_datetime(nil), ar_date(nil), ar_ago(nil)]
    assert_includes ar_ago(2.hours.ago), "ago"
  end

  test "ar_icon is hidden from screen readers unless it has a label" do
    assert_includes ar_icon("copy"), 'aria-hidden="true"'
    labelled = ar_icon("more", label: "More actions")
    assert_includes labelled, 'aria-label="More actions"'
    assert_includes labelled, 'role="img"'
    assert_includes labelled, "ar-icon--dots"
    assert_raises(KeyError) { ar_icon("no-such-icon") }
  end

  test "ar_discount_state tells active, used up and expired apart" do
    active  = Discount.new(remaining: 1, expires_at: 1.day.from_now)
    used_up = Discount.new(remaining: 0, expires_at: 1.day.from_now)
    expired = Discount.new(remaining: 1, expires_at: 1.day.ago)

    assert_equal ["active", "Active"], ar_discount_state(active)
    assert_equal ["usedup", "Used up"], ar_discount_state(used_up)
    assert_equal ["expired", "Expired"], ar_discount_state(expired)
  end

  test "ar_usage draws the used share and copes with a total of zero" do
    assert_includes ar_usage(5, 10), 'width="50.0"'
    assert_includes ar_usage(5, 10), "5 of 10 used"
    assert_includes ar_usage(0, 0), 'width="0"'
    assert_includes ar_usage(20, 10), 'width="100" height="4" rx="2" class="fill"'
  end

  test "ar_delta describes the change against the previous period" do
    assert_equal "No change vs previous 7 days", ar_delta(0, 0, "7 days")
    assert_equal "No change vs previous 7 days", ar_delta(10, 10, "7 days")
    assert_includes ar_delta(5, 0, "7 days"), "New"
    assert_includes ar_delta(15, 10, "7 days"), "▲ 50%"
    assert_includes ar_delta(5, 10, "7 days"), "▼ 50%"
    assert_includes ar_delta(5, 10, "7 days"), 'class="down"'
  end

  test "ar_sparkline draws something for any number of values" do
    [[], [3], [0, 0, 0], [1, 5, 2]].each do |values|
      assert_includes ar_sparkline(values), "<svg"
    end
  end

  test "nice_axis picks round steps with a little headroom" do
    assert_equal [1, 2], nice_axis(0)
    assert_equal [1, 2], nice_axis(1)
    step, steps = nice_axis(87)
    assert_operator step * steps, :>=, 87
    assert_includes [20, 25, 50], step
    assert_operator nice_axis(0.4, integer: false).first, :<, 1
    assert_equal 1, nice_axis(0.4).first
  end

  test "ar_page_series keeps at most seven slots" do
    assert_equal [1, 2, 3], ar_page_series(2, 3)
    assert_equal (1..7).to_a, ar_page_series(4, 7)
    assert_equal [1, 2, 3, 4, :gap, 12], ar_page_series(1, 12)
    assert_equal [1, :gap, 5, 6, 7, :gap, 12], ar_page_series(6, 12)
    assert_equal [1, :gap, 9, 10, 11, 12], ar_page_series(12, 12)
  end

  test "ar_pager renders nothing without results" do
    assert_nil ar_pager(nil)
  end

  test "charts show their empty message when there is no data" do
    assert_includes visitors_chart([]), "No traffic recorded in this period."
    assert_includes sales_chart(nil), "No sales recorded in this period."
  end

  test "breakdown_card ranks rows and has an empty state" do
    card = breakdown_card("Countries", [["Italy", 3], ["Germany", 1]])
    assert_includes card, "Italy"
    assert_includes card, "75%"
    assert_includes card, "25%"

    assert_includes breakdown_card("Countries", []), "No data for this period."
    assert_includes breakdown_card("Countries", [], blank: "Nothing yet."), "Nothing yet."
    assert_includes breakdown_card("Countries", [["Italy", 0]]), "0%"
  end

  test "admin_section maps each admin controller to its sidebar entry" do
    { "products" => :products, "games" => :games, "discounts" => :discounts,
      "faqs" => :faqs, "response_templates" => :response_templates, "expenses" => :expenses, "recurring_expenses" => :expenses, "orders" => :orders, "tags" => nil }.each do |name, section|
      define_singleton_method(:controller_name) { name }
      section ? assert_equal(section, admin_section, name) : assert_nil(admin_section, name)
    end

    define_singleton_method(:controller_name) { "dashboard" }
    { "index" => :overview, "order_show" => :orders, "products_index" => :products, "games_index" => :games,
      "discount_index" => :discounts, "faq_index" => :faqs, "response_templates_index" => :response_templates, "expenses_index" => :expenses, "expense_show" => :expenses, "analytics" => :analytics }.each do |action, section|
      define_singleton_method(:action_name) { action }
      assert_equal section, admin_section, action
    end
  end
end
