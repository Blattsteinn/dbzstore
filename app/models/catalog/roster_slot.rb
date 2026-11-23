# One of the three featured portrait slots in a game page's hero ("roster").
# Set up in the admin's game editor: a product to link to plus custom art.
# A slot is shown only while its product is live in that game; a slot
# without art falls back to the product's photo.
class RosterSlot < ApplicationRecord
    POSITIONS = [1, 2, 3].freeze
    IMAGE_TYPES = ProductImage::IMAGE_TYPES

    belongs_to :game
    belongs_to :product, optional: true

    # Portrait art. The original upload is kept; `portrait` cuts out the part chosen
    # in the editor's cropper (crop_x/y/w/h, fractions 0–1 of the original).
    # :portrait = uncropped fallback, :source = what the cropper shows.
    PORTRAIT = { resize_to_limit: [600, 800], format: :webp, saver: { quality: 80, strip: true } }.freeze
    CROP_FIELDS = %i[crop_x crop_y crop_w crop_h].freeze

    has_one_attached :art do |attachable|
        attachable.variant :portrait, **PORTRAIT, preprocessed: true
        attachable.variant :source, resize_to_limit: [1600, 1600], format: :webp, saver: { quality: 82, strip: true }
    end

    # Editor checkbox: drop the uploaded art (ignored when a new file comes with it).
    attribute :remove_art, :boolean, default: false

    validates :position, inclusion: { in: POSITIONS }, uniqueness: { scope: :game_id }
    validate :crop_is_inside_the_image
    validate :product_is_in_game
    validate :art_is_an_image, if: -> { attachment_changes["art"] }

    after_save_commit :purge_removed_art

    def cropped?
        CROP_FIELDS.all? { |field| self[field].present? }
    end

    # The art as shown on the game page: the chosen crop, or the whole image.
    def portrait
        crop = crop_in_pixels
        crop ? art.variant(crop: crop, **PORTRAIT) : art.variant(:portrait)
    end

    private

    # [left, top, width, height] in pixels of the original, clamped to its size;
    # nil without a crop or when the image size can't be read.
    def crop_in_pixels
        return unless cropped? && art.attached?

        art.analyze unless art.analyzed?
        width, height = art.metadata.values_at("width", "height").map(&:to_i)
        return unless width.positive? && height.positive?

        left = (crop_x * width).round.clamp(0, width - 1)
        top  = (crop_y * height).round.clamp(0, height - 1)
        [left, top, (crop_w * width).round.clamp(1, width - left), (crop_h * height).round.clamp(1, height - top)]
    end

    def crop_is_inside_the_image
        values = CROP_FIELDS.map { |field| self[field] }
        return if values.all?(&:nil?)
        return errors.add(:base, "Crop is incomplete; pick the art’s crop again") if values.any?(&:nil?)

        x, y, w, h = values
        inside = [x, y].all? { |v| v.between?(0, 1) } && w.positive? && h.positive? &&
                 x + w <= 1.001 && y + h <= 1.001
        errors.add(:base, "Crop must be inside the image") unless inside
    end

    def product_is_in_game
        return if product.nil? || game.nil? || product.game_name == game.name

        errors.add(:product, "must be one of #{game.official_name}’s products")
    end

    def art_is_an_image
        return unless art.attached?

        errors.add(:art, "must be a PNG, JPEG, WebP or GIF") unless IMAGE_TYPES.include?(art.blob.content_type)
    end

    def purge_removed_art
        return unless remove_art

        self.remove_art = false # purging touches the record; don't run again
        art.purge_later if art.attached? && !attachment_changes["art"]
    end
end
