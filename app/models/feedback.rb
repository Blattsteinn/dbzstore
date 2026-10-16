class Feedback < ApplicationRecord
    belongs_to :order

    validates :rating, presence: true, numericality: {
        only_integer: true,
        greater_than: 0,
        less_than_or_equal_to: 5 }

    validates :feedback, presence: true, length: { minimum: 5, maximum: 255 }
    validates :order, uniqueness: true
    validate :order_must_be_purchased, on: :create

    private

    # A pending order's public_id is visible to whoever started the checkout,
    # paid or not — only real purchases may leave a (public) review.
    def order_must_be_purchased
        errors.add(:order, "must be paid before it can be reviewed") if order && !order.purchased?
    end
end
