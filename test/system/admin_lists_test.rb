require "application_system_test_case"

# Admin lists and shell in a real browser: whole-row links, ⋯ menus, the delete
# dialog, instant filters, reorder mode, copy buttons, the phone sidebar, chart
# tooltips and the slug-rename notice (row_link / menu / admin_confirm /
# auto_submit / sortable / clipboard / admin_nav / analytics_chart / reveal controllers).
class AdminListsTest < ApplicationSystemTestCase
  setup do
    @dokkan = Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    @first  = make_product("Alpha Account", priority: 1)
    @second = make_product("Beta Account", priority: 2, visibility: "hidden")
    @third  = make_product("Gamma Account", priority: 3)
    @order = Order.create!(email: "=buyer@example.com", status: "paid", contact_information: "discordname", stripe_fee: 110)
    @order.order_items.create!(product: @first, variant: @first.variants.first, quantity: 1, price: 3999)
    sign_in_admin
  end

  def make_product(title, priority:, visibility: "live")
    product = Product.create!(title: title, priority: priority, visibility: visibility, game_name: "dokkan",
                              deliverables: "static", payment_type: "single_payment")
    Variant.create!(product: product, title: "Android", price: 3999, stock: 2)
    product
  end

  def row(product)
    find("tr[data-href='#{edit_product_path(product)}']")
  end

  def open_menu(table_row)
    table_row.find("details.ar-menu-wrap summary").click
    table_row.find("details.ar-menu-wrap[open] .ar-menu")
  end

  # --- Rows and menus ---

  test "clicking anywhere on a row opens the record" do
    visit dashboard_products_path

    row(@second).find("td", text: "Hidden").click

    assert_current_path edit_product_path(@second)
  end

  test "a row's menu opens without opening the record, one at a time, and closes on Escape or outside" do
    visit dashboard_products_path

    menu = open_menu(row(@first))
    assert_current_path dashboard_products_path, ignore_query: true
    assert menu.matches_css?(".ar-menu--floating")
    within(menu) { assert_link "Edit"; assert_button "Duplicate" }

    open_menu(row(@second))
    assert_selector "details.ar-menu-wrap[open]", count: 1

    send_keys :escape
    assert_no_selector "details.ar-menu-wrap[open]"

    open_menu(row(@third))
    find("h1").click
    assert_no_selector "details.ar-menu-wrap[open]"
  end

  test "deleting from a row's menu goes through the dialog" do
    visit dashboard_products_path

    open_menu(row(@third)).click_button "Delete product…"
    within "dialog.ar-dialog" do
      assert_selector "h2", text: "Gamma Account"
      click_button "Cancel"
    end
    assert Product.exists?(@third.id)

    open_menu(row(@third)).click_button "Delete product…"
    within("dialog.ar-dialog") { find("button[value=confirm]").click }

    assert_text "deleted"
    assert_no_selector "tr[data-href='#{edit_product_path(@third)}']"
    assert_not Product.exists?(@third.id)
  end

  test "duplicating from the menu opens the copy in the editor" do
    visit dashboard_products_path

    open_menu(row(@first)).click_button "Duplicate"

    assert_selector "h1", text: "Alpha Account Copy"
  end

  # --- Filters ---

  test "the product search and filters apply as you type or choose" do
    visit dashboard_products_path

    fill_in "Search products", with: "beta"
    assert_no_selector "tr[data-href='#{edit_product_path(@first)}']"
    assert_selector "tr[data-href='#{edit_product_path(@second)}']"
    assert_includes current_url, "q=beta"

    click_link "Clear"
    assert_selector "tr[data-href]", count: 3

    find("select[name=visibility]").select("Hidden")
    assert_selector "tr[data-href]", count: 1
    assert_includes current_url, "visibility=hidden"

    find("select[name=game_name]").select("Dragon Ball Legends")
    assert_no_selector "tr[data-href]"
    assert_includes current_url, "game_name=legends"
  end

  test "the order search applies as you type" do
    Order.create!(email: "other@example.com", status: "paid")
    visit dashboard_orders_path
    assert_selector "tr[data-href]", count: 2

    fill_in "Search orders", with: "discordna"

    assert_selector "tr[data-href]", count: 1
    assert_selector "tr[data-href='#{dashboard_order_path(@order)}']"
  end

  test "choosing a game narrows the orders and keeps the status" do
    visit dashboard_orders_path(status: "paid")
    find("select[name=game_name]").select("Dragon Ball Legends")
    assert_no_selector "tr[data-href]"

    find("select[name=game_name]").select("DBZ Dokkan Battle")
    assert_selector "tr[data-href]", count: 1
    assert_selector ".ar-seg a[aria-current=true]", text: "Paid"
  end

  # --- Reorder mode ---

  test "reorder mode moves rows with the arrow keys and saves the new order" do
    visit dashboard_products_path(game_name: "dokkan", reorder: 1)
    titles = -> { all(".ar-sortable li .title").map(&:text) }

    assert_equal ["Alpha Account", "Beta Account", "Gamma Account"], titles.call
    assert_button "Save order", disabled: true

    grip = find("button[aria-label='Move Gamma Account']")
    grip.send_keys :up
    grip.send_keys :up
    assert_equal ["Gamma Account", "Alpha Account", "Beta Account"], titles.call
    assert_equal %w[1 2 3], all(".ar-sortable li .pos").map(&:text)

    find("button[aria-label='Move Alpha Account']").send_keys :down
    assert_equal ["Gamma Account", "Beta Account", "Alpha Account"], titles.call

    click_button "Save order"
    assert_text "Store order updated."
    assert_equal [3, 2, 1], [@first, @second, @third].map { |product| product.reload.priority }
  end

  test "ticking Featured in reorder mode puts the account first on the game page" do
    visit dashboard_products_path(game_name: "dokkan", reorder: 1)
    assert_button "Save order", disabled: true

    find("input[aria-label='Feature Gamma Account']").check
    click_button "Save order"
    assert_text "Store order updated."
    assert_equal [false, false, true], [@first, @second, @third].map { |product| product.reload.featured }

    visit game_products_path("dokkan")
    assert_selector ".gp-group:first-child.gp-group--featured a.product-box", text: "Gamma Account", count: 1
  end

  test "reorder mode moves rows by dragging" do
    visit dashboard_products_path(game_name: "dokkan", reorder: 1)
    items = all(".ar-sortable li")

    items[0].drag_to(items[2])

    assert_equal ["Beta Account", "Gamma Account", "Alpha Account"], all(".ar-sortable li .title").map(&:text)
    assert_button "Save order", disabled: false
    assert_no_selector ".ar-sortable li.is-dragging"
  end

  # --- Revenue ---

  test "hovering revenue shows the amount before fees and the Stripe fees" do
    visit dashboard_path

    card = find(".ar-stat", text: "Revenue")
    assert_selector ".ar-stat__value", text: "€38.89"
    assert_no_selector ".ar-tip", visible: true

    card.hover
    assert_selector ".ar-tip", text: /Before fees: €39\.99\s+Stripe fees: €1\.10/

    find("h1").hover
    assert_no_selector ".ar-tip", visible: true
  end

  test "an additional cost typed on the order page lowers the revenue and the copied row" do
    visit dashboard_order_path(@order)
    assert_field "Amount (optional)", with: "0.00"

    fill_in "Amount (optional)", with: "abc"
    click_button "Save cost"
    assert_text "Additional cost must be an amount"

    fill_in "Amount (optional)", with: "12,50"
    click_button "Save cost"
    assert_field "Amount (optional)", with: "12.50"
    assert_equal "€26.39", find("button", text: "Copy row for Excel")["data-clipboard-text-value"].split("\t")[6]

    visit dashboard_path
    assert_selector ".ar-stat__value", text: "€26.39"
  end

  # --- Export ---

  test "orders are exported all at once or for picked dates" do
    visit dashboard_orders_path
    assert_no_link "All orders"

    find("summary", text: "Export CSV").click
    assert_equal export_orders_path, URI(find_link("All orders")[:href]).request_uri
    assert_field "From", with: Date.current.beginning_of_month.to_s
    find_field("From").set(Date.current - 1)
    assert_field "To", with: Date.current.to_s
    assert_button "Export these dates"

    find("h1").click
    assert_no_button "Export these dates"
  end

  # --- Copy buttons ---

  test "copy buttons put the order id and the formula-safe Excel row on the clipboard" do
    visit dashboard_orders_path
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "clipboard", { configurable: true, value: {
        writeText: (text) => { window.__copied = text; return Promise.resolve() }
      } })
    JS

    # The copy button only shows while the order id is hovered.
    find(".ar-copy").hover
    find("button[aria-label='Copy order ID']").click
    assert_selector "button[aria-label='Copy order ID']", text: "✓"
    assert_equal @order.public_id, page.evaluate_script("window.__copied")

    find("button[aria-label='Copy row for Excel']").click
    cells = page.evaluate_script("window.__copied").split("\t")
    assert_equal @order.public_id, cells[0]
    assert_equal "'=buyer@example.com", cells[1]
    assert_equal ["Alpha Account", "Android", "paid", "€39.99", "€38.89"], cells[2..6]
    assert_match(/\A\d{4}-\d{2}-\d{2}\z/, cells[7])
    assert_equal "discordname", cells[8]
    assert_no_text "€38.89"

    # The row itself was not opened by clicking its buttons.
    assert_current_path dashboard_orders_path, ignore_query: true
  end

  test "a response template is copied with its line breaks, without opening it" do
    text = "Hello,\n\nyour \"order\" is on its way."
    ResponseTemplate.create!(title: "Delay", text: text)
    visit dashboard_response_templates_path
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "clipboard", { configurable: true, value: {
        writeText: (text) => { window.__copied = text; return Promise.resolve() }
      } })
    JS

    button = find("button[data-controller=clipboard]", text: "Copy")
    button.click

    assert_selector "button[data-controller=clipboard]", text: "✓"
    assert_equal text, page.evaluate_script("window.__copied")
    assert_current_path dashboard_response_templates_path
  end

  # --- Shell ---

  test "on a phone the Menu button opens the sidebar, and Escape or an outside tap closes it" do
    resize_to(390, 800)
    visit dashboard_path
    button = find(".ar-topbar button", text: "Menu")

    assert_no_selector ".ar-side", visible: true
    button.click
    assert_selector ".ar-shell.is-nav-open .ar-side"
    assert_equal "true", button["aria-expanded"]

    send_keys :escape
    assert_no_selector ".ar-shell.is-nav-open"
    assert_equal "false", button["aria-expanded"]

    # A tap on the page beside the open sidebar.
    button.click
    assert_selector ".ar-shell.is-nav-open"
    assert page.evaluate_script("!!document.elementFromPoint(300, 400).closest('.ar-main a')"), "expected a link under the tap"
    page.execute_script("document.addEventListener('turbo:visit', () => { window.__visited = true })")
    page.driver.browser.action.move_to_location(300, 400).click.perform
    assert_no_selector ".ar-shell.is-nav-open"
    assert_not page.evaluate_script("!!window.__visited"), "the tap opened the link under it"

    button.click
    within(".ar-side") { click_link "Orders" }
    assert_current_path dashboard_orders_path
  end

  # --- Analytics chart ---

  test "hovering a chart point shows its details" do
    Ahoy::Visit.create!(started_at: Time.current, visitor_token: "visitor-1", country: "Italy")
    visit dashboard_analytics_path
    assert_no_selector ".ar-tip", visible: true

    first(".ar-chart .hit").hover
    assert_selector ".ar-tip", text: /Unique visitors: \d/

    find("h1").hover
    assert_no_selector ".ar-tip", visible: true
  end

  # --- Game form ---

  test "renaming a game's slug shows the warning only while it differs" do
    visit edit_game_path(@dokkan)
    notice = "[data-reveal-target=notice]"
    assert_no_selector notice

    fill_in "URL slug", with: "dokkan-battle"
    assert_selector notice

    fill_in "URL slug", with: "dokkan"
    assert_no_selector notice
  end

  # --- Expenses ---

  test "the end date only shows for marketing, and leads to the orders placed until then" do
    visit new_expense_path
    assert_no_field "Runs until"

    fill_in "Name", with: "Reddit ads"
    fill_in "Amount", with: "14"
    select "Marketing", from: "Category"
    assert_field "Runs until"
    select "Hosting", from: "Category"
    assert_no_field "Runs until"
    select "Marketing", from: "Category"
    find_field("Date").set(Date.current - 2)
    find_field("Runs until").set(Date.current)
    click_on "Add expense"

    assert_selector ".ar-tabs a[aria-current=page]", text: "Marketing"
    find("tr", text: "Reddit ads").find("td", text: "Running").click
    assert_selector "h1", text: "Reddit ads"
    assert_selector "td", text: @order.email
    assert_selector ".ar-stat", text: /Revenue minus cost\s+€24\.89/
  end
end
