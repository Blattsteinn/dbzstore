class Order < ApplicationRecord
    # Statuses that mean the customer actually paid.
    PURCHASED_STATUSES = %w[paid processing delivered].freeze

    before_validation :generate_public_id, on: :create
    validates :status, inclusion: { in: %w[pending paid processing delivered cancelled refunded] }
    validates :email, presence: true

    # after_create_commit { PurchaseSuccess.successful_purchase(self).deliver_later }

    belongs_to :user, optional: true
    has_many :order_items, dependent: :destroy
    has_many :feedbacks, dependent: :destroy
    has_many :support_messages, dependent: :destroy

    belongs_to :discount, optional: true

    # A pending order holds one use of its discount code (taken at checkout);
    # destroying it (cancelled / expired / failed checkout) gives the use back.
    after_destroy :release_discount, if: -> { status == "pending" && discount_id.present? }

    def paid?
        status == "paid"
    end

    def purchased?
        PURCHASED_STATUSES.include?(status)
    end

    # Destroys the order only if it is still pending. Row-locked, so the cancel
    # link, the checkout.session.expired webhook and PurgeAbandonedOrdersJob can't
    # all destroy it (and give its discount use back more than once).
    def destroy_if_pending
        with_lock { destroy if status == "pending" }
    rescue ActiveRecord::RecordNotFound # already destroyed by one of the others
        false
    end

    # Marks a pending order paid: takes stock (static) or claims the oldest
    # available code (serial — quantity is always 1, so one serial per order),
    # and creates the thank-you code. Stripe can deliver the same event more than
    # once (even concurrently), so the row is locked and only a still-pending
    # order is processed — never one the admin already moved on.
    # Returns [discount, serial, deliverables] (Product::DELIVERABLES); discount is
    # nil if already processed.
    def fulfill!
        discount = nil
        deliverables = "static"
        serial = nil

        with_lock do
            next unless status == "pending"

            order_items.includes(variant: :product).find_each do |item|
                deliverables = item.variant.product.deliverables
                if item.variant.product.serial?
                    serial = item.variant.claim_serial!(item)
                    serial = nil if serial&.no_code_test?
                    Rails.logger.warn("No serial left for variant ##{item.variant.id} (order #{public_id})") unless serial
                elsif item.variant.stock >= item.quantity
                    item.variant.decrement!(:stock, item.quantity)
                else
                    Rails.logger.warn(
                        "Insufficient stock for variant ##{item.variant.id} " \
                        "(stock: #{item.variant.stock}, needed: #{item.quantity})")
                end
            end
            update!(status: "paid")

            # The thank-you code is locked to the game just purchased and expires
            # three months from now (see Discount#default_expires_at).
            discount = Discount.create!(
                code: SecureRandom.alphanumeric(10).upcase,
                amount: 1, remaining: 1, percentage: 20,
                game_name: order_items.first&.product&.game_name
            )
        end

        [discount, serial, deliverables]
    end

    # Stripe's back link doesn't close the session — it stays payable until it
    # expires. :closed once it can no longer be paid, :paid if it already was,
    # :unknown if Stripe couldn't be reached.
    def close_stripe_session
        return :closed if stripe_session_id.blank?

        Stripe::Checkout::Session.expire(stripe_session_id)
        :closed
    rescue Stripe::InvalidRequestError
        # Only open sessions can be expired — this one is already complete or expired.
        begin
            Stripe::Checkout::Session.retrieve(stripe_session_id).status == "complete" ? :paid : :closed
        rescue Stripe::StripeError => e
            log_stripe_error(e)
            :unknown
        end
    rescue Stripe::StripeError => e
        log_stripe_error(e)
        :unknown
    end

    def generate_public_id
        self.public_id ||= SecureRandom.alphanumeric(20).upcase
    end

    private

    def release_discount
        discount&.release!
    end

    def log_stripe_error(e)
        Rails.logger.error("Stripe error closing #{stripe_session_id}: #{e.class}: #{e.message}")
    end
end
