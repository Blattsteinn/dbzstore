class Discount < ApplicationRecord
  MAX_PERCENTAGE = 90
  DEFAULT_LIFETIME = 3.months

  before_validation :default_expires_at, on: :create

  validates :code, presence: true, uniqueness: true
  validates :amount, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :remaining, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :percentage, numericality: { only_integer: true, greater_than_or_equal_to: 0,
                                         less_than_or_equal_to: MAX_PERCENTAGE }

  # --- Checkout ---

  def self.redeem_code(code, game)
    discount = find_by(code: code)
    discount if discount&.valid_for_game?(game) && discount.redeem!
  end

  # --- State (read-only) ---

  def available?
    remaining.positive? && !expired?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  # Locked to the game it was issued for. A blank game_name means
  # the code is not restricted (legacy issue that predate game locking).
  def valid_for_game?(game)
    game_name.blank? || game_name == game.to_s
  end

  # --- Redemption (writes) ---

  # Called when the order is created (the use is held while the
  # customer is on Stripe); #release! gives it back if that checkout is
  # cancelled or expires.
  def redeem!
    return false if expired?
    taken = self.class.where(id: id).where("remaining > 0")
                .update_all("remaining = remaining - 1") == 1
    reload if taken
    taken
  end

  # Gives back a use taken by #redeem! (never above the code's amount).
  def release!
    self.class.where(id: id).update_all("remaining = LEAST(remaining + 1, amount)")
    reload
  end

  private

  def default_expires_at
    self.expires_at ||= DEFAULT_LIFETIME.from_now
  end
end
