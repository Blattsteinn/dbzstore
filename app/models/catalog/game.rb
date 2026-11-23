class Game < ApplicationRecord
    has_many :tags, dependent: :destroy
    # Game page hero roster (up to 3 featured slots); edited inside the game form.
    has_many :roster_slots, -> { order(:position) }, dependent: :destroy
    # Blank new slots (no product, no art) are skipped instead of saved.
    accepts_nested_attributes_for :roster_slots,
        reject_if: ->(attributes) { attributes["id"].blank? && attributes["product_id"].blank? && attributes["art"].blank? }

    # Cover art shown on the storefront roster/tiles. Games without an upload
    # fall back to app/assets/images/<name>.jpg (see ApplicationHelper#game_image_path).
    # :thumb (600) and :tile (1200) are served together as a srcset.
    has_one_attached :image do |attachable|
        attachable.variant :thumb, resize_to_limit: [600, 600], format: :webp, saver: { quality: 75, strip: true }, preprocessed: true
        attachable.variant :tile, resize_to_limit: [1200, 1200], format: :webp, saver: { quality: 80, strip: true }, preprocessed: true
    end

    IMAGE_TYPES = ProductImage::IMAGE_TYPES

    # `name` is the URL slug (/:game/products) and the value stored in
    # products.game_name / discounts.game_name.
    validates :name, presence: true,
        uniqueness: { case_sensitive: false },
        format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "may only contain lowercase letters, digits and dashes" }
    validates :official_name, presence: true
    validate :image_is_an_image, if: -> { attachment_changes["image"] }

    before_validation { self.name = name.to_s.strip.downcase }
    after_update :rename_game_references, if: :saved_change_to_name?
    before_destroy :ensure_no_products, prepend: true # before the tags are destroyed

    def products
        Product.where(game_name: name)
    end

    # The three roster slots for the editor: saved ones, plus new blanks for the rest.
    def roster_slots_for_form
        RosterSlot::POSITIONS.map do |position|
            roster_slots.find { |slot| slot.position == position } || roster_slots.build(position: position)
        end
    end

    private

    # Products and discounts reference games by name string, so a slug change
    # has to follow them or they'd be orphaned.
    def rename_game_references
        old_name, new_name = saved_change_to_name
        Product.where(game_name: old_name).update_all(game_name: new_name, updated_at: Time.current)
        Discount.where(game_name: old_name).update_all(game_name: new_name, updated_at: Time.current)
    end

    def ensure_no_products
        return unless products.exists?

        errors.add(:base, "Game still has #{products.count} product(s); move or delete them first")
        throw :abort
    end

    def image_is_an_image
        return unless image.attached?

        errors.add(:image, "must be a PNG, JPEG, WebP or GIF") unless IMAGE_TYPES.include?(image.blob.content_type)
    end
end
