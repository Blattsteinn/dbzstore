require "test_helper"

class ProductImageTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "single_payment")
  end

  def image_with(fixture, content_type)
    ProductImage.new(product: @product).tap do |product_image|
      product_image.image.attach(io: file_fixture(fixture).open, filename: fixture, content_type: content_type)
    end
  end

  test "an image file is required" do
    product_image = ProductImage.new(product: @product)

    assert_not product_image.valid?
    assert product_image.errors[:image].any?
  end

  test "a PNG is accepted and a text file is rejected" do
    assert image_with("game.png", "image/png").valid?

    not_an_image = image_with("not_an_image.txt", "text/plain")
    assert_not not_an_image.valid?
    assert_includes not_an_image.errors[:image], "must be a PNG, JPEG, WebP or GIF"
  end

  test "stored_image? is false until the upload is saved" do
    assert_not ProductImage.new(product: @product).stored_image?

    product_image = image_with("game.png", "image/png")
    assert_not product_image.stored_image?

    product_image.save!
    assert product_image.stored_image?
  end

  test "saving a new image queues the variant processing job" do
    product_image = image_with("game.png", "image/png")

    assert_enqueued_with(job: ProcessImageVariantsJob) { product_image.save! }
  end

  test "the served sizes are 600, 1200 and 1600 webp without metadata" do
    product_image = image_with("game.png", "image/png").tap(&:save!)

    { thumbnail: 600, display: 1200, hero: 1600 }.each do |size, pixels|
      transformations = product_image.public_send(size).variation.transformations

      assert_equal [pixels, pixels], transformations[:resize_to_limit]
      assert_equal :webp, transformations[:format]
      assert transformations[:saver][:strip]
    end
  end

  test "without a file there are no variants" do
    product_image = ProductImage.new(product: @product)

    assert_nil product_image.thumbnail
    assert_nil product_image.display
    assert_nil product_image.hero
  end

  test "the product's primary image is the one with the lowest priority" do
    later = image_with("game.png", "image/png").tap { |image| image.priority = 2; image.save! }
    first = image_with("game.png", "image/png").tap { |image| image.priority = 1; image.save! }

    assert_equal first.image.blob, @product.reload.primary_image.blob
    assert_not_equal later.image.blob, @product.primary_image.blob
  end
end
