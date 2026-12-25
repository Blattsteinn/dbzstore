require "application_system_test_case"

# The product editor in a real browser: unsaved-changes bar, delivery switch,
# adding/removing variants, codes and images, the game-change notice and the
# delete dialog (dirty_form / deliverables / insert_variant / insert_image /
# remove_row / reveal / admin_confirm controllers).
class AdminProductEditorTest < ApplicationSystemTestCase
  setup do
    Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    @product = Product.create!(title: "Starter Account", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "single_payment")
    @variant = Variant.create!(product: @product, title: "Android", price: 3999, stock: 2)
    sign_in_admin
  end

  UNSAVED = "[data-dirty-form-target=state]".freeze

  def open_editor(product = @product)
    visit edit_product_path(product)
    assert_selector "h1", text: product.title
  end

  def save
    click_button "Save changes"
    assert_current_path dashboard_products_path, ignore_query: true
  end

  test "the save bar shows unsaved changes only while the form differs from the saved product" do
    open_editor
    assert_no_selector UNSAVED

    fill_in "Title", with: "Starter Account v2", match: :first
    assert_selector UNSAVED, text: "Unsaved changes"

    fill_in "Title", with: "Starter Account", match: :first
    assert_no_selector UNSAVED
  end

  test "leaving with unsaved changes asks first; saving does not" do
    open_editor
    fill_in "Title", with: "Renamed Account", match: :first

    dismiss_confirm("Leave without saving? Your changes will be lost.") { click_link "Cancel" }
    assert_current_path edit_product_path(@product)

    save
    assert_equal "Renamed Account", @product.reload.title
  end

  test "switching delivery to unique codes swaps the stock field for the codes box" do
    open_editor
    assert_field "Stock"
    assert_no_selector "textarea[aria-label='Add codes']"

    select "Unique code per unit", from: "Delivery"
    assert_no_field "Stock"
    assert_selector "textarea[aria-label='Add codes']"

    find("textarea[aria-label='Add codes']").set("CODE-1\nCODE-2\n\nCODE-1")
    save

    assert @product.reload.serial?
    assert_equal %w[CODE-1 CODE-2 CODE-1], @variant.reload.serials.pluck(:code)
    assert_equal 3, @variant.stock

    open_editor
    select "Same delivery for every buyer", from: "Delivery"
    assert_field "Stock"
    assert_no_selector "textarea[aria-label='Add codes']"
  end

  test "a new variant can be added and saved" do
    open_editor

    click_button "Add variant"
    assert_selector "details.ar-variant", count: 2
    within all("details.ar-variant").last do
      assert_text "New variant"
      fill_in "Title", with: "iOS"
      fill_in "Price", with: "49,99"
      fill_in "Stock", with: "4"
    end
    save

    ios = @product.variants.find_by!(title: "iOS")
    assert_equal [4999, 4], [ios.price, ios.stock]
  end

  test "a variant added after switching to codes shows the codes box" do
    open_editor
    select "Unique code per unit", from: "Delivery"

    click_button "Add variant"

    within all("details.ar-variant").last do
      assert_selector "textarea[aria-label='Add codes']"
      assert_no_field "Stock"
    end
  end

  test "removing a variant strikes it through until saved, and can be undone" do
    extra = Variant.create!(product: @product, title: "iOS", price: 4999, stock: 1)
    open_editor
    row = find("details.ar-variant", text: "iOS")

    row.find("button[aria-label='Remove variant iOS']").click
    assert_selector "details.ar-variant.is-removed", text: "iOS"
    assert_selector UNSAVED
    undo = row.find("button", text: "Undo")
    assert_equal "Undo: Remove variant iOS", undo["aria-label"]

    undo.click
    assert_no_selector "details.ar-variant.is-removed"
    assert_no_selector UNSAVED

    row.find("button[aria-label='Remove variant iOS']").click
    save
    assert_not Variant.exists?(extra.id)
    assert Variant.exists?(@variant.id)
  end

  test "a single code can be removed from a variant" do
    @product.update!(deliverables: "serial", variants_attributes: [{ id: @variant.id, new_serial_codes: "KEEP-1\nDROP-2" }])
    open_editor
    assert_text "2 codes = 2 in stock"

    find("button[aria-label='Remove code DROP-2']").click
    assert_selector "li.is-removed", text: "DROP-2"
    save

    assert_equal %w[KEEP-1], @variant.reload.serials.pluck(:code)
    assert_equal 1, @variant.stock
  end

  test "an image can be added, and removed again" do
    open_editor
    assert_no_selector ".ar-image"

    click_button "Add image"
    assert_selector ".ar-image", count: 1
    find(".ar-image input[type=file]").attach_file(file_fixture("game.png").to_s)
    save
    assert_equal 1, @product.reload.product_images.count

    open_editor
    assert_selector ".ar-image img"
    find("button[aria-label='Remove image']").click
    assert_selector ".ar-image.is-removed"
    save
    assert_equal 0, @product.reload.product_images.count
  end

  test "changing the game shows the tags warning only while it differs" do
    open_editor
    notice = "[data-reveal-target=notice]"
    assert_no_selector notice

    select "Dragon Ball Legends", from: "Game"
    assert_selector notice

    select "DBZ Dokkan Battle", from: "Game"
    assert_no_selector notice
  end

  test "deleting asks in the dialog: cancel keeps the product, confirm deletes it" do
    open_editor

    click_button "Delete product…"
    within "dialog.ar-dialog" do
      assert_selector "h2", text: "Delete “Starter Account”?"
      assert_text "1 variant"
      assert_button "Delete product"
      click_button "Cancel"
    end
    assert_no_selector "dialog.ar-dialog[open]"
    assert Product.exists?(@product.id)

    click_button "Delete product…"
    within("dialog.ar-dialog") { click_button "Delete product" }

    assert_current_path dashboard_products_path, ignore_query: true
    assert_text "deleted"
    assert_not Product.exists?(@product.id)
  end

  test "a sale is started and ended from the editor" do
    last_day = 5.days.from_now.to_date
    open_editor
    fill_in "Sale (%)", with: "25"
    fill_in "Last day", with: last_day
    assert_selector UNSAVED
    save
    assert_equal [25, last_day], [@product.reload.sale_percentage, @product.sale_ends_on]

    open_editor
    assert_selector ".ar-badge", text: "On sale"
    fill_in "Sale (%)", with: "0"
    save
    assert_not @product.reload.on_sale?
  end
end
