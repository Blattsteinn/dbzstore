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

  test "redeem! fails when the discount has expired" do
    discount = Discount.create!(code: "EXPIRED10", amount: 1, remaining: 1, expires_at: 1.day.ago)

    assert_not discount.redeem!
    assert_equal 1, discount.reload.remaining
  end
end
