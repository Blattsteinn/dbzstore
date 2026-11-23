class Product < ApplicationRecord
    # Rarity tier shown as a badge on storefront cards (common < rare < epic).
    # Epic cards get the gold BUY button.
    TIERS = %w[common rare epic].freeze

    # How the purchase is delivered. "static": the same delivery for every buyer.
    # "serial": each unit of a variant's stock is a unique Serial code.
    DELIVERABLES = %w[static serial].freeze

    scope :visible, -> { where(visibility: "live") }
    scope :for_game, ->(name) { where(game_name: name) }
    scope :by_priority, -> { order(priority: :asc) }

    has_many :product_images, -> { order(priority: :asc) }, dependent: :destroy
    accepts_nested_attributes_for :product_images, allow_destroy: true,
        reject_if: ->(attrs) {  attrs["image"].blank? }

    has_many :order_items, dependent: :nullify
    has_many :roster_slots, dependent: :nullify # a deleted product leaves its game-page slot empty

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

    def live?
      visibility == "live"
    end

    def units_sold
      order_items.joins(:order).where(orders: { status: Order::PURCHASED_STATUSES }).sum(:quantity)
    end

    # Copy with variants, descriptions and tags, saved in one transaction.
    # Serials and images are not copied.
    def duplicate!
      copy = dup
      copy.title = "#{title} Copy"
      copy.tag_ids = tag_ids
      variants.each do |variant|
        copy.variants.build(variant.attributes.except("id", "product_id", "created_at", "updated_at"))
      end
      localized_descriptions.each do |description|
        copy.localized_descriptions.build(description: description.description, language_id: description.language_id)
      end
      copy.save!
      copy
    end

    # Reorder mode: { "product id" => "priority" }. Returns how many products changed.
    def self.reorder!(priorities)
      priorities = priorities.to_h.compact_blank.transform_keys(&:to_s).transform_values(&:to_i)
      changed = where(id: priorities.keys).reject { |product| product.priority == priorities[product.id.to_s] }

      transaction do
        changed.each { |product| product.update!(priority: priorities[product.id.to_s]) }
      end
      changed.size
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
