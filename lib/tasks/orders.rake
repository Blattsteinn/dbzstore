namespace :orders do
  desc "Queue a Stripe fee lookup for every paid order that has no fee saved"
  task backfill_stripe_fees: :environment do
    orders = Order.awaiting_fee
    puts "Queueing #{orders.count} order(s)..."
    orders.find_each { |order| StripeFeeJob.perform_later(order) }
  end
end
