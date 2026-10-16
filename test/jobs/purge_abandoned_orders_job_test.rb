require "test_helper"

class PurgeAbandonedOrdersJobTest < ActiveJob::TestCase
  test "destroys pending orders past Stripe's session lifetime and frees their discount use" do
    discount = Discount.create!(code: "HELD20", amount: 1, remaining: 0, percentage: 20)
    abandoned = Order.create!(email: "gone@example.com", discount: discount, created_at: 26.hours.ago)

    PurgeAbandonedOrdersJob.perform_now

    assert_not Order.exists?(abandoned.id)
    assert_equal 1, discount.reload.remaining
  end

  test "keeps recent pending orders (checkout may still be paid)" do
    recent = Order.create!(email: "paying@example.com", created_at: 2.hours.ago)

    PurgeAbandonedOrdersJob.perform_now

    assert Order.exists?(recent.id)
  end

  test "never touches orders that are not pending" do
    paid = Order.create!(email: "paid@example.com", status: "paid", created_at: 3.days.ago)
    cancelled = Order.create!(email: "cancel@example.com", status: "cancelled", created_at: 3.days.ago)

    PurgeAbandonedOrdersJob.perform_now

    assert Order.exists?(paid.id)
    assert Order.exists?(cancelled.id)
  end
end
