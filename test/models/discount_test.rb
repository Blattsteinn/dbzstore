require "test_helper"

class DiscountTest < ActiveSupport::TestCase
  test "available? is true while it has remaining uses and is not expired" do
    discount = Discount.create!(code: "OK10", amount: 5, remaining: 5)

    assert discount.available?
  end

  test "available? is false when exhausted" do
    discount = Discount.create!(code: "GONE10", amount: 5, remaining: 0)

    assert_not discount.available?
  end

  test "available? is false when expired" do
    discount = Discount.create!(code: "OLD10", amount: 5, remaining: 5, expires_at: 1.day.ago)

    assert discount.expired?
    assert_not discount.available?
  end

  test "expires_at defaults to three months from creation" do
    discount = Discount.create!(code: "NEW10", amount: 1, remaining: 1)

    assert_in_delta 3.months.from_now, discount.expires_at, 5.seconds
  end

  test "expires_at is kept when explicitly provided" do
    explicit = 2.weeks.from_now
    discount = Discount.create!(code: "CUSTOM10", amount: 1, remaining: 1, expires_at: explicit)

    assert_in_delta explicit, discount.expires_at, 1.second
  end

  test "valid_for_game? accepts the locked game and rejects others" do
    discount = Discount.create!(code: "DOKKAN10", amount: 1, remaining: 1, game_name: "dokkan")

    assert discount.valid_for_game?("dokkan")
    assert_not discount.valid_for_game?("legends")
  end

  test "valid_for_game? accepts any game when game_name is blank" do
    discount = Discount.create!(code: "ANY10", amount: 1, remaining: 1)

    assert discount.valid_for_game?("dokkan")
    assert discount.valid_for_game?("legends")
  end

  test "percentage must be a whole number between 0 and MAX_PERCENTAGE" do
    discount = Discount.new(code: "PCT", amount: 1, remaining: 1)

    [0, 20, Discount::MAX_PERCENTAGE].each do |pct|
      discount.percentage = pct
      assert discount.valid?, "#{pct}% should be valid"
    end

    [-5, Discount::MAX_PERCENTAGE + 1, 100, 150, 12.5].each do |pct|
      discount.percentage = pct
      assert_not discount.valid?, "#{pct}% should be invalid"
    end
  end

  test "redeem! takes one use" do
    discount = Discount.create!(code: "TAKE10", amount: 2, remaining: 2)

    assert discount.redeem!
    assert_equal 1, discount.remaining
  end

  test "redeem! fails without touching remaining when no uses are left" do
    discount = Discount.create!(code: "EMPTY10", amount: 1, remaining: 1)
    Discount.where(id: discount.id).update_all(remaining: 0) # another checkout took it

    assert_not discount.redeem!
    assert_equal 0, discount.reload.remaining
  end

  test "release! gives a use back but never above amount" do
    discount = Discount.create!(code: "BACK10", amount: 1, remaining: 0)

    discount.release!
    assert_equal 1, discount.remaining

    discount.release!
    assert_equal 1, discount.remaining
  end

  test "redeem! fails when the discount has expired" do
    discount = Discount.create!(code: "EXPIRED10", amount: 1, remaining: 1, expires_at: 1.day.ago)

    assert_not discount.redeem!
    assert_equal 1, discount.reload.remaining
  end
end
