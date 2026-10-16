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

    def generate_public_id
        self.public_id ||= SecureRandom.alphanumeric(20).upcase
    end

    private

    def release_discount
        discount&.release!
    end
end
