require "test_helper"

class StripeFeeJobTest < ActiveJob::TestCase
  Transaction = Struct.new(:fee, :currency)
  Charge = Struct.new(:balance_transaction)
  Intent = Struct.new(:latest_charge)
  Session = Struct.new(:payment_intent)

  setup do
    @order = Order.create!(email: "buyer@example.com", status: "paid", stripe_session_id: "cs_fee")
  end

  def with_transaction(transaction, &block)
    Stripe::Checkout::Session.stub :retrieve, ->(_params) { Session.new(Intent.new(Charge.new(transaction))) }, &block
  end

  test "saves the fee Stripe charged without touching updated_at" do
    params = nil
    session = Session.new(Intent.new(Charge.new(Transaction.new(85, "eur"))))
    before = @order.reload.updated_at

    Stripe::Checkout::Session.stub :retrieve, ->(given) { params = given; session } do
      StripeFeeJob.perform_now(@order)
    end

    assert_equal 85, @order.reload.stripe_fee
    assert_equal before, @order.updated_at
    assert_equal({ id: "cs_fee", expand: [ "payment_intent.latest_charge.balance_transaction" ] }, params)
  end

  test "tries again later while Stripe has no fee yet or can't be reached" do
    with_transaction(nil) do
      assert_enqueued_with(job: StripeFeeJob, args: [ @order ]) { StripeFeeJob.perform_now(@order) }
    end
    Stripe::Checkout::Session.stub :retrieve, ->(_params) { raise Stripe::APIConnectionError, "down" } do
      assert_enqueued_jobs(1, only: StripeFeeJob) { StripeFeeJob.perform_now(@order) }
    end

    assert_nil @order.reload.stripe_fee
  end

  test "never saves a fee in another currency" do
    with_transaction(Transaction.new(85, "usd")) { StripeFeeJob.perform_now(@order) }

    assert_nil @order.reload.stripe_fee
  end

  test "doesn't ask Stripe when the fee is known or there was no checkout" do
    @order.update!(stripe_fee: 85)
    manual = Order.create!(email: "manual@example.com", status: "paid")

    Stripe::Checkout::Session.stub :retrieve, ->(_params) { flunk "Stripe must not be called" } do
      StripeFeeJob.perform_now(@order)
      StripeFeeJob.perform_now(manual)
    end

    assert_equal 85, @order.reload.stripe_fee
    assert_nil manual.reload.stripe_fee
  end

  test "awaiting_fee finds only paid checkouts without a fee" do
    Order.create!(email: "known@example.com", status: "paid", stripe_session_id: "cs_known", stripe_fee: 85)
    Order.create!(email: "pending@example.com", stripe_session_id: "cs_pending")
    Order.create!(email: "manual@example.com", status: "paid")

    assert_equal [ @order ], Order.awaiting_fee.to_a
  end
end
