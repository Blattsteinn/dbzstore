class Order < ApplicationRecord

    # pending: sent to Stripe Checkout. 
    # paid: Stripe confirmed payment (webhook).
    # refunded: set by the admin.
    STATUSES = %w[pending paid refunded].freeze

    # Statuses that mean the customer actually paid.
    PURCHASED_STATUSES = %w[paid].freeze

    ITEM_GROSS_SQL = "COALESCE(order_items.price, 0) * order_items.quantity".freeze
    ITEM_FEE_SQL = <<~SQL.squish.freeze
      CASE WHEN order_items.id = (SELECT MIN(first_items.id) FROM order_items first_items WHERE first_items.order_id = orders.id)
      THEN COALESCE(orders.stripe_fee, 0) ELSE 0 END
    SQL
    ITEM_NET_SQL = "#{ITEM_GROSS_SQL} - #{ITEM_FEE_SQL}".freeze

    scope :placed_between, ->(from, to) { where(created_at: from&.beginning_of_day..to&.end_of_day) }
    scope :awaiting_fee, -> { where(status: PURCHASED_STATUSES, stripe_fee: nil).where.not(stripe_session_id: nil) }

    before_validation :generate_public_id, on: :create
    validates :status, inclusion: { in: STATUSES }

    # Customer-typed text is capped: it's stored, emailed to the owner and shown in the dashboard.
    EMAIL_MAX_LENGTH = 254
    CONTACT_MAX_LENGTH = 100
    
    # Length is checked on create only, so an older, longer row can still change status.
    validates :email, presence: true
    validates :email, length: { maximum: EMAIL_MAX_LENGTH }, on: :create
    validates :contact_information, length: { maximum: CONTACT_MAX_LENGTH }, on: :create

    belongs_to :user, optional: true
    has_many :order_items, dependent: :destroy

    belongs_to :discount, optional: true

    # A pending order holds one use of its discount code (taken at checkout);
    # destroying it (cancelled / expired / failed checkout) gives the use back.
    after_destroy :release_discount, if: -> { status == "pending" && discount_id.present? }

    def paid?
        status == "paid"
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
