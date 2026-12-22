require "test_helper"

class ProcessImageVariantsJobTest < ActiveJob::TestCase
  setup do
    product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    @product_image = ProductImage.new(product: product)
    @product_image.image.attach(io: file_fixture("game.png").open, filename: "game.png", content_type: "image/png")
    @product_image.save!
  end

  test "it prepares the thumbnail, display and hero variants" do
    assert_difference -> { @product_image.image.blob.variant_records.count }, 3 do
      ProcessImageVariantsJob.perform_now(@product_image.id)
    end
  end

  test "running it again makes no new variants" do
    ProcessImageVariantsJob.perform_now(@product_image.id)

    assert_no_difference -> { @product_image.image.blob.variant_records.count } do
      ProcessImageVariantsJob.perform_now(@product_image.id)
    end
  end

  test "an image that was deleted in the meantime is skipped" do
    @product_image.destroy

    assert_nothing_raised { ProcessImageVariantsJob.perform_now(@product_image.id) }
  end
end
