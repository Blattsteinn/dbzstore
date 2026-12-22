require "test_helper"

class ProductsHelperTest < ActionView::TestCase
  # Stand-ins: the helpers only read these attributes.
  FakeTag = Struct.new(:name)
  FakeVariant = Struct.new(:stock)
  FakeProduct = Struct.new(:tags, :variants)

  # --- money ---

  test "convert_from_cents turns cents into euros" do
    assert_equal 39.99, convert_from_cents(3999)
    assert_equal 0.05, convert_from_cents(5)
    assert_equal 0, convert_from_cents(nil)
  end

  test "euro formats cents with the symbol first and a thousands comma" do
    assert_equal "€39.99", euro(3999)
    assert_equal "€1,284.50", euro(128450)
    assert_equal "€0.05", euro(5)
    assert_equal "€0.00", euro(nil)
  end

  test "split_euro wraps the symbol and the cents so they can be styled smaller" do
    assert_equal '<span class="ev-cur">€</span>39<span class="ev-ct">.99</span>', split_euro(3999)
    assert_equal '<span class="ev-cur">€</span>1,284<span class="ev-ct">.50</span>', split_euro(128450)
    assert_equal '<span class="ev-cur">€</span>0<span class="ev-ct">.00</span>', split_euro(nil)
    assert_predicate split_euro(3999), :html_safe?
  end

  # --- markdown ---

  test "markdown renders formatting and turns bare URLs into links" do
    html = markdown("**bold** and https://example.com")

    assert_includes html, "<strong>bold</strong>"
    assert_includes html, '<a href="https://example.com">https://example.com</a>'
  end

  test "markdown keeps single line breaks" do
    assert_includes markdown("first\nsecond"), "<br>"
  end

  test "markdown drops script tags, event handlers and javascript: links" do
    html = markdown(<<~MD)
      Hello <script>alert(1)</script>

      <img src="x" onerror="alert(2)">

      [click](javascript:alert(3))

      <a href="https://example.com" onclick="alert(4)">link</a>
    MD

    assert_no_match(/<script/i, html)
    assert_no_match(/onerror|onclick/i, html)
    assert_no_match(/javascript:/i, html)
    assert_includes html, "Hello"
  end

  test "demote_headings moves every heading down one level" do
    assert_equal "<h2>Title</h2><h3 class=\"x\">Sub</h3>", demote_headings("<h1>Title</h1><h2 class=\"x\">Sub</h2>")
  end

  test "demote_headings stops at h6 and leaves other tags alone" do
    assert_equal "<h6>Deep</h6><header>Top</header><hr>", demote_headings("<h6>Deep</h6><header>Top</header><hr>")
  end

  test "spec_sheet marks a bold-only paragraph as a section heading" do
    html = spec_sheet("<p><strong>Cards:</strong></p><p><strong>Bold</strong> and more</p><p>plain</p>")

    assert_equal '<p class="md-h"><strong>Cards:</strong></p><p><strong>Bold</strong> and more</p><p>plain</p>', html
  end

  test "spec_sheet ignores a trailing line break in a bold-only paragraph" do
    assert_includes spec_sheet("<p><strong>Cards:</strong><br></p>"), '<p class="md-h">'
  end

  # --- badges, tags, stock ---

  test "rarity_badge shows the tier and falls back to common" do
    assert_equal '<span class="ev-rarity ev-rarity--epic">Epic</span>', rarity_badge("epic")
    assert_equal '<span class="ev-rarity ev-rarity--common">Common</span>', rarity_badge("legendary")
    assert_equal '<span class="ev-rarity ev-rarity--common">Common</span>', rarity_badge(nil)
  end

  test "stat_chip splits a leading count from its label" do
    assert_equal '<span class="ev-stat"><b>10</b><span>LRs</span></span>', stat_chip(FakeTag.new("10 LRs"))
    assert_equal '<span class="ev-stat"><span>Global</span></span>', stat_chip(FakeTag.new("Global"))
  end

  test "stat_chip gives stone tags the gold gem" do
    chip = stat_chip(FakeTag.new("14,000 stones"))

    assert_equal '<span class="ev-stat ev-stat--stone"><span class="ev-gem" aria-hidden="true"></span>' \
                 "<b>14,000</b><span>stones</span></span>", chip
  end

  test "stat_chip escapes a tag name" do
    chip = stat_chip(FakeTag.new("<b>x</b>"))

    assert_not_includes chip, "<b>x</b>"
    assert_includes chip, "&lt;b&gt;x&lt;/b&gt;"
  end

  test "stat_tags puts stone tags first, then sorts by name, up to the limit" do
    product = FakeProduct.new([FakeTag.new("Global"), FakeTag.new("10 LRs"), FakeTag.new("14,000 stones")], [])

    assert_equal ["14,000 stones", "10 LRs", "Global"], stat_tags(product).map(&:name)
    assert_equal ["14,000 stones", "10 LRs"], stat_tags(product, limit: 2).map(&:name)
  end

  test "sold_out? is true only when no variant has stock" do
    assert sold_out?(FakeProduct.new([], [FakeVariant.new(0), FakeVariant.new(nil)]))
    assert sold_out?(FakeProduct.new([], []))
    assert_not sold_out?(FakeProduct.new([], [FakeVariant.new(0), FakeVariant.new(1)]))
  end
end
