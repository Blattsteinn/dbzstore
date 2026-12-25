require "test_helper"

class OrderTest < ActiveSupport::TestCase
  test "destroy_if_pending destroys a pending order and frees its discount use" do
    discount = Discount.create!(code: "HOLD", amount: 1, remaining: 0)
    order = Order.create!(email: "a@example.com", discount: discount)

    assert order.destroy_if_pending
    assert_not Order.exists?(order.id)
    assert_equal 1, discount.reload.remaining
  end

  test "destroy_if_pending leaves a paid order alone" do
    order = Order.create!(email: "a@example.com", status: "paid")

    assert_not order.destroy_if_pending
    assert Order.exists?(order.id)
  end

  test "destroy_if_pending on an order someone else already destroyed is a no-op" do
    discount = Discount.create!(code: "TWICE", amount: 2, remaining: 0)
    order = Order.create!(email: "a@example.com", discount: discount)
    Order.find(order.id).destroy # e.g. the expiry webhook got there first

    assert_not order.destroy_if_pending
    assert_equal 1, discount.reload.remaining # given back once, not twice
  end

  test "email and contact information have a maximum length" do
    order = Order.new(email: "#{'a' * 250}@example.com", contact_information: "x" * 101)

    assert_not order.valid?
    assert order.errors[:email].any?
    assert order.errors[:contact_information].any?

    assert Order.new(email: "buyer@example.com", contact_information: "x" * 100).valid?
  end

  test "a new order is pending and gets a 20-character public id" do
    order = Order.create!(email: "buyer@example.com")

    assert_equal "pending", order.status
    assert_not order.paid?
    assert_match(/\A[A-Z0-9]{20}\z/, order.public_id)
    assert_not_equal order.public_id, Order.create!(email: "buyer@example.com").public_id
  end

  test "the public id never changes once set" do
    order = Order.create!(email: "buyer@example.com")

    assert_no_changes -> { order.reload.public_id } do
      order.update!(status: "paid")
    end
    assert order.paid?
  end

  test "the status is pending, paid or refunded and nothing else" do
    Order::STATUSES.each do |status|
      assert Order.new(email: "buyer@example.com", status: status).valid?, "#{status} should be valid"
    end

    assert_not Order.new(email: "buyer@example.com", status: "shipped").valid?
    assert_not Order.new(email: "", status: "pending").valid?
  end

  test "an older order with an over-long email can still change status" do
    order = Order.create!(email: "buyer@example.com")
    order.update_columns(email: "#{'a' * 300}@example.com")

    assert order.update(status: "refunded")
  end

  test "deleting a paid order does not give its discount use back" do
    discount = Discount.create!(code: "SPENT", amount: 1, remaining: 0)
    order = Order.create!(email: "buyer@example.com", status: "paid", discount: discount)

    order.destroy

    assert_equal 0, discount.reload.remaining
  end

  test "the additional cost is zero by default and typed in euros" do
    order = Order.create!(email: "buyer@example.com")
    assert_equal [ 0, "0.00" ], [ order.additional_cost, order.additional_cost_euros ]

    { "89.99" => 8999, "1,284.50" => 128_450, "5,99" => 599, "€ 12" => 1200, " " => 0 }.each do |input, cents|
      order.additional_cost_euros = input
      assert order.valid?, input
      assert_equal cents, order.additional_cost
    end

    %w[abc -5 1.234 1000000.01 99999999999].each do |input|
      order.additional_cost_euros = input
      assert_not order.valid?, input
      assert_equal 1, order.errors[:additional_cost].size
    end
  end

  test "the net total is after the fee and the additional cost, and unknown without the fee" do
    order = Order.new(email: "buyer@example.com", additional_cost: 1500)
    order.order_items.build(quantity: 1, price: 2000)
    assert_nil order.net_total

    order.stripe_fee = 80
    assert_equal [ 2000, 420 ], [ order.total, order.net_total ]
  end
end
