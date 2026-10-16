class ProductImage < ApplicationRecord
    belongs_to :product, touch: true
    has_one_attached :image

    # Uploads the forms accept; every variant is re-encoded to webp anyway.
    IMAGE_TYPES = %w[image/png image/jpeg image/webp image/gif].freeze

    validates :image, presence: true
    validate :image_is_an_image, if: -> { attachment_changes["image"] }
    after_create_commit :process_variants, if: -> { image.attached? }

    # strip: drop EXIF/ICC metadata from the served copies (originals keep it).
    THUMB_OPTS   = { resize_to_limit: [600, 600],   format: :webp, saver: { quality: 75, strip: true } }.freeze
    DISPLAY_OPTS = { resize_to_limit: [1200, 1200], format: :webp, saver: { quality: 80, strip: true } }.freeze
    HERO_OPTS    = { resize_to_limit: [1600, 1600], format: :webp, saver: { quality: 80, strip: true } }.freeze

    def thumbnail
      return unless image.attached?

      image.variant(**THUMB_OPTS)
    end

    def display
      return unless image.attached?

      image.variant(**DISPLAY_OPTS)
    end

    def hero
      return unless image.attached?

      image.variant(**HERO_OPTS)
    end

    # False while a new upload is only assigned (e.g. re-rendering a failed
    # save), when the blob has no URL yet.
    def stored_image?
      image.attached? && image.blob.persisted?
    end

    private

    def image_is_an_image
      return unless image.attached?

      errors.add(:image, "must be a PNG, JPEG, WebP or GIF") unless IMAGE_TYPES.include?(image.blob.content_type)
    end

    def process_variants
      ProcessImageVariantsJob.perform_later(id)
    end
end
