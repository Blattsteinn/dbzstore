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

  test "excel_cell removes tabs and newlines, also in front of a formula" do
    assert_equal "a b c", excel_cell("a\tb\r\nc")
    assert_equal "'=1+1", excel_cell("\t=1+1")
  end

  test "excel_row joins the cells with tabs" do
    assert_equal "ID1\t'=evil@example.com\t", excel_row(["ID1", "=evil@example.com", nil])
  end
end
