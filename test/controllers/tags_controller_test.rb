require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @game = Game.create!(name: "dokkan", official_name: "Dokkan Battle")
  end

  def sign_in_as_admin
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  test "create requires an admin" do
    assert_no_difference("Tag.count") do
      post tags_url, params: { tag: { name: "10 LRs", game_id: @game.id } }
    end
    assert_redirected_to new_user_session_path

    sign_in User.create!(email: "user@example.com", password: "password123", admin: false)
    assert_no_difference("Tag.count") do
      post tags_url, params: { tag: { name: "10 LRs", game_id: @game.id } }
    end
    assert_redirected_to root_path
  end

  test "admin creates a tag and returns to that game's products dashboard" do
    sign_in_as_admin

    assert_difference("Tag.count", 1) do
      post tags_url, params: { tag: { name: "10 LRs", game_id: @game.id } }
    end
    assert_redirected_to dashboard_products_path(game_name: "dokkan", tab: "tags")
  end

  test "duplicate tag names are rejected" do
    sign_in_as_admin
    Tag.create!(game: @game, name: "10 LRs")

    assert_no_difference("Tag.count") do
      post tags_url, params: { tag: { name: "10 lrs", game_id: @game.id } }
    end
    assert_match /already been taken/, flash[:alert]
  end

  test "admin deletes a tag" do
    sign_in_as_admin
    tag = Tag.create!(game: @game, name: "10 LRs")

    assert_difference("Tag.count", -1) { delete tag_url(tag) }
    assert_redirected_to dashboard_products_path(game_name: "dokkan", tab: "tags")
  end

  test "products dashboard lists tags for the selected game" do
    sign_in_as_admin
    Tag.create!(game: @game, name: "144 Z-medals")

    get dashboard_products_url(game_name: "dokkan", tab: "tags")

    assert_response :ok
    assert_select "td .ar-tag", text: "144 Z-medals"
  end

  test "product editor lets an admin attach tags" do
    sign_in_as_admin
    tag = Tag.create!(game: @game, name: "144 Z-medals")
    product = Product.create!(title: "Account", game_name: "dokkan")

    get edit_product_url(product)
    assert_select "input[type=checkbox][name='product[tag_ids][]'][value='#{tag.id}']"

    patch product_url(product), params: { product: { tag_ids: ["", tag.id] } }
    assert_equal [tag], product.reload.tags
  end
  test "a tag for a game that doesn't exist is refused" do
    sign_in_as_admin

    assert_no_difference("Tag.count") do
      post tags_url, params: { tag: { name: "10 LRs", game_id: 0 } }
    end

    assert_redirected_to dashboard_products_path(game_name: "", tab: "tags")
    assert_match(/Tag not created/, flash[:alert])
  end
end
