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
end
