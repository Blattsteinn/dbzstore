class Product < ApplicationRecord
    # Rarity tier shown as a badge on storefront cards (common < rare < epic).
    # Epic cards get the gold BUY button.
    TIERS = %w[common rare epic].freeze

    # How the purchase is delivered. "static": the same delivery for every buyer.
    # "serial": each unit of a variant's stock is a unique Serial code.
    DELIVERABLES = %w[static serial].freeze

    MAX_SALE_PERCENTAGE = 90

    scope :visible, -> { where(visibility: "live") }
    scope :for_game, ->(name) { where(game_name: name) }
    scope :by_priority, -> { order(priority: :asc) }

    has_many :product_images, -> { order(priority: :asc) }, dependent: :destroy
    accepts_nested_attributes_for :product_images, allow_destroy: true,
        reject_if: ->(attrs) {  attrs["image"].blank? }

    has_many :order_items, dependent: :nullify

    has_many :variants, -> { order(:id) }, dependent: :destroy
    accepts_nested_attributes_for :variants, allow_destroy: true, reject_if: :all_blank

    has_many :localized_descriptions, dependent: :destroy
    accepts_nested_attributes_for :localized_descriptions, allow_destroy: true, 
        reject_if: ->(attrs) { attrs["description"].blank? }

    # Tags are per game; attached in the product editor (not shown on the storefront yet).
    has_many :product_tags, dependent: :destroy
    has_many :tags, through: :product_tags
    after_update :drop_tags_from_other_games, if: :saved_change_to_game_name?
    before_validation :sync_stock_with_serials, if: :serial?

    validates :deliverables,    inclusion: { in: DELIVERABLES }
    validates :payment_type,    presence: true
    validates :title,           presence: true
    validates :visibility,      presence: true
    validates :tier,            inclusion: { in: TIERS }
    validates :sale_percentage, numericality: { only_integer: true, in: 0..MAX_SALE_PERCENTAGE }

    def primary_image
        product_images.first&.image
    end

    def thumbnail
      product_images.first&.thumbnail
    end

    def display_image
      product_images.first&.display
    end

    def hero_image
      product_images.first&.hero
    end

    def serial?
      deliverables == "serial"
    end

    def on_sale?
      sale_percentage.positive? && (sale_ends_on.nil? || sale_ends_on >= Date.current)
    end

    def live?
      visibility == "live"
    end

    def units_sold
      order_items.joins(:order).where(orders: { status: Order::PURCHASED_STATUSES }).sum(:quantity)
    end

    # Tags available to attach in the editor: the ones belonging to this product's game.
    def available_tags
      Tag.for_game_name(game_name).order(:name)
    end

    private

    # A serial product's stock is the number of serials each variant holds.
    def sync_stock_with_serials
      variants.each do |variant|
        variant.stock = variant.live_serials_count unless variant.marked_for_destruction?
      end
    end

    def drop_tags_from_other_games
      product_tags.where.not(tag_id: available_tags.select(:id)).destroy_all
    end
end
