class Discount < ApplicationRecord
    validates :code, presence: true, uniqueness: true

    validates :amount, presence: true, numericality: {
        only_integer: true,
        greater_than_or_equal_to: 0}

    validates :remaining, presence: true, numericality: {
        only_integer: true,
        greater_than_or_equal_to: 0}

  before_validation :default_expires_at, on: :create

  # Discounts last three months (a purchase-generated code expires three
  # months after the purchase that created it).
  DEFAULT_LIFETIME = 3.months

  # Usable while it still has redemptions left and has not passed its end date.
  def available?
    remaining.positive? && !expired?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  # A discount is locked to the game it was issued for. A blank game_name means
  # the code is not restricted (legacy/admin codes that predate game locking).
  def valid_for_game?(game)
    game_name.blank? || game_name == game.to_s
  end

  def redeem!
    return false unless available?
    update!(remaining: remaining - 1)
  end

  private

  def default_expires_at
    self.expires_at ||= DEFAULT_LIFETIME.from_now
  end
end
