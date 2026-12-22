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
    refunded = Order.create!(email: "refund@example.com", status: "refunded", created_at: 3.days.ago)

    PurgeAbandonedOrdersJob.perform_now

    assert Order.exists?(paid.id)
    assert Order.exists?(refunded.id)
  end
  test "an order that gets paid while the job runs is not purged" do
    order = Order.create!(email: "slow@example.com", status: "pending", created_at: 26.hours.ago)

    # The webhook marks it paid after the job picked it up but before the job locks it.
    Order.class_eval do
      alias_method :destroy_if_pending_without_race, :destroy_if_pending
      define_method(:destroy_if_pending) do
        Order.where(id: id).update_all(status: "paid")
        destroy_if_pending_without_race
      end
    end

    begin
      PurgeAbandonedOrdersJob.perform_now
    ensure
      Order.class_eval do
        alias_method :destroy_if_pending, :destroy_if_pending_without_race
        remove_method :destroy_if_pending_without_race
      end
    end

    assert_equal "paid", order.reload.status
  end
end
