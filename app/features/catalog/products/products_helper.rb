require 'redcarpet'

MARKDOWN_RENDERER = Redcarpet::Markdown.new(
  Redcarpet::Render::HTML.new(hard_wrap: true, filter_html: true, link_attributes: { target: "_blank", rel: "noopener noreferrer" }),
  autolink: true, tables: true
)

module ProductsHelper
    def convert_from_cents(cents)
        return 0 if cents.nil?
        cents /= 100.0
    end

    def markdown(text)
        sanitize(MARKDOWN_RENDERER.render(text))
    end

    # Storefront price, symbol first: 3999 → "€39.99".
    def euro(cents)
        number_to_currency(cents.to_i / 100.0, unit: "€", format: "%u%n", delimiter: ",")
    end

    # PriceConcepts "B": big euros, small raised € and cents — 3999 →
    # <span class="ev-cur">€</span>39<span class="ev-ct">.99</span>.
    # Sizing comes from the wrapping .ev-amount (parts are em-relative).
    def split_euro(cents)
        euros, cts = format("%.2f", cents.to_i / 100.0).split(".")
        safe_join([tag.span("€", class: "ev-cur"), number_with_delimiter(euros.to_i), tag.span(".#{cts}", class: "ev-ct")])
    end

    def sale_notice(product)
        return unless product.on_sale?
        ends = " until #{product.sale_ends_on.strftime("%-d %B")}" if product.sale_ends_on
        tag.p(safe_join([tag.b("#{product.sale_percentage}% off"), ends]), class: "ev-sale-until")
    end

    def sold_out?(product)
        product.variants.none? { |variant| variant.stock.to_i > 0 }
    end

    def featured_products(products, limit: 3)
        products.partition { |product| !sold_out?(product) }.flatten.first(limit)
    end

    def product_groups(products)
        featured, rest = products.partition { |product| product.featured? && !sold_out?(product) }
        by_tier = rest.group_by(&:tier)
        { "featured" => featured, **by_tier.slice(*Product::TIERS.reverse) }.compact_blank
    end

    # RarityBadge: diamond-pip tier tag (common / rare / epic).
    def rarity_badge(tier)
        tier = Product::TIERS.include?(tier) ? tier : "common"
        tag.span(tier.capitalize, class: "ev-rarity ev-rarity--#{tier}")
    end

    # Product tags shown as StatChips, stone counts first.
    def stat_tags(product, limit: nil)
        tags = product.tags.sort_by { |t| [stone_tag?(t) ? 0 : 1, t.name.downcase] }
        limit ? tags.first(limit) : tags
    end

    # StatChip for a tag: a leading count is the chip's number ("14,000 stones"
    # → 14,000 + "stones"); a tag without one ("Global") is all label text.
    # Stone tags get the gold gem.
    def stat_chip(product_tag)
        name = product_tag.name
        value, label = name.match(/\A([+\-]?\d[\d.,]*[kKmM]?\+?)\s+(.+)\z/)&.captures || [nil, name]
        stone = stone_tag?(product_tag)

        tag.span(class: ["ev-stat", ("ev-stat--stone" if stone)]) do
            safe_join([
                (tag.span(class: "ev-gem", "aria-hidden": true) if stone),
                (tag.b(value) if value),
                (tag.span(label) if label)
            ].compact)
        end
    end

    # Spec-sheet description: a paragraph that is only bold text
    # ("**Cards:**") is a section heading, styled like h2/h3.
    def spec_sheet(html)
        fragment = Nokogiri::HTML5.fragment(html)
        fragment.css("p").each do |p|
            children = p.element_children.reject { |child| child.name == "br" }
            next unless children.size == 1 && children.first.name == "strong"
            next unless p.text.strip == children.first.text.strip

            p["class"] = "md-h"
        end
        fragment.to_html
    end

    # Admin-authored markdown descriptions may use level-1 headings (#), but
    # product pages already have one h1 (the product title). Demote every
    # heading in the rendered HTML by one level so pages keep a single h1.
    def demote_headings(html)
        html.gsub(%r{<(/?)h([1-6])([ >])}) do
            slash, level, rest = Regexp.last_match.captures
            "<#{slash}h#{[level.to_i + 1, 6].min}#{rest}"
        end
    end

    private

    def stone_tag?(product_tag)
        product_tag.name.match?(/stone/i)
    end
end
