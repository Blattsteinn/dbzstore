require "test_helper"

class FestivalTest < ActiveSupport::TestCase
  JST = ActiveSupport::TimeZone["Asia/Tokyo"]

  test "Legends Festival 2026 runs from 21 Nov 12:00 to 30 Jan 15:00 JST, on the Legends page only" do
    assert_nil Festival.active_for("legends", now: JST.parse("2026-11-21 11:59"))
    assert_equal "Legends Festival 2026", Festival.active_for("legends", now: JST.parse("2026-11-21 12:00")).name
    assert Festival.active_for("legends", now: JST.parse("2027-01-30 14:59"))
    assert_nil Festival.active_for("legends", now: JST.parse("2027-01-30 15:00"))
    assert_nil Festival.active_for("dokkan", now: JST.parse("2026-12-01 12:00"))
  end

  test "time_left splits into days, hours, minutes, seconds and stops at zero" do
    festival = Festival.active_for("legends", now: JST.parse("2026-12-01 12:00"))

    assert_equal [61, 3, 0, 0], festival.time_left(JST.parse("2026-11-30 12:00"))
    assert_equal [0, 0, 0, 1], festival.time_left(JST.parse("2027-01-30 14:59:59"))
    assert_equal [0, 0, 0, 0], festival.time_left(JST.parse("2027-02-01 00:00"))
  end

  test "dates are written the way the game announces them" do
    festival = Festival.active_for("legends", now: JST.parse("2026-12-01 12:00"))

    assert_equal "2026/11/21 12:00 (JST)", Festival.jst(festival.starts_at)
    assert_equal "2027/1/30 15:00 (JST)", Festival.jst(festival.ends_at)
  end
end
