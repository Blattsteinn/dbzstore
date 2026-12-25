class Order < ApplicationRecord

    # pending: sent to Stripe Checkout. 
    # paid: Stripe confirmed payment (webhook).
    # refunded: set by the admin.
    STATUSES = %w[pending paid refunded].freeze

    # Statuses that mean the customer actually paid.
    PURCHASED_STATUSES = %w[paid].freeze

    ITEM_GROSS_SQL = "COALESCE(order_items.price, 0) * order_items.quantity".freeze
    FIRST_ITEM_SQL = "order_items.id = (SELECT MIN(first_items.id) FROM order_items first_items WHERE first_items.order_id = orders.id)".freeze
    ITEM_FEE_SQL = "CASE WHEN #{FIRST_ITEM_SQL} THEN COALESCE(orders.stripe_fee, 0) ELSE 0 END".freeze
    ITEM_COST_SQL = "CASE WHEN #{FIRST_ITEM_SQL} THEN orders.additional_cost ELSE 0 END".freeze
    ITEM_NET_SQL = "#{ITEM_GROSS_SQL} - #{ITEM_FEE_SQL} - #{ITEM_COST_SQL}".freeze

    scope :placed_between, ->(from, to) { where(created_at: from&.beginning_of_day..to&.end_of_day) }
    scope :for_game_name, ->(name) { where(id: OrderItem.joins(:product).where(products: { game_name: name }).select(:order_id)) }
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

    MAX_ADDITIONAL_COST = 100_000_000
    validates :additional_cost, numericality: { only_integer: true, in: 0..MAX_ADDITIONAL_COST,
                                                message: "must be an amount between €0 and €1,000,000, like 12.99" }

    belongs_to :user, optional: true
    has_many :order_items, dependent: :destroy

    belongs_to :discount, optional: true

    # A pending order holds one use of its discount code (taken at checkout);
    # destroying it (cancelled / expired / failed checkout) gives the use back.
    after_destroy :release_discount, if: -> { status == "pending" && discount_id.present? }

    def additional_cost_euros
        format("%.2f", additional_cost / 100.0) if additional_cost
    end

    def additional_cost_euros=(value)
        self.additional_cost = value.blank? ? 0 : Euros.to_cents(value)
    end

    def total
        order_items.sum { |item| item.price.to_i * item.quantity.to_i }
    end

    def net_total
        total - stripe_fee - additional_cost if stripe_fee
    end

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
