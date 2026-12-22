require "test_helper"

class LocalizedDescriptionTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "single_payment")
    @english = Language.create!(name: "en", full_name: "English")
    @german = Language.create!(name: "de", full_name: "Deutsch")
  end

  test "the description text is required" do
    description = @product.localized_descriptions.build(language: @english, description: " ")

    assert_not description.valid?
    assert description.errors[:description].any?
  end

  test "a product has one description per language" do
    @product.localized_descriptions.create!(language: @english, description: "Hello")

    again = @product.localized_descriptions.build(language: @english, description: "Hello again")
    assert_not again.valid?
    assert again.errors[:language].any?

    assert @product.localized_descriptions.build(language: @german, description: "Hallo").valid?
  end

  test "another product can use the same language" do
    @product.localized_descriptions.create!(language: @english, description: "Hello")
    other = Product.create!(title: "Other", game_name: "dokkan", visibility: "live",
                            deliverables: "static", payment_type: "single_payment")

    assert other.localized_descriptions.build(language: @english, description: "Hi").valid?
  end

  test "the editor's nested attributes skip blank descriptions" do
    @product.update!(localized_descriptions_attributes: [
      { language_id: @english.id, description: "Hello" },
      { language_id: @german.id, description: "" }
    ])

    assert_equal [@english], @product.localized_descriptions.map(&:language)
    assert_equal [@product.localized_descriptions.first], @english.localized_descriptions.to_a
  end

  test "deleting the product deletes its descriptions" do
    description = @product.localized_descriptions.create!(language: @english, description: "Hello")

    @product.destroy

    assert_not LocalizedDescription.exists?(description.id)
    assert Language.exists?(@english.id)
  end
end
