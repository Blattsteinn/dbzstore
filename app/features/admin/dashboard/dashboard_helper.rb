module DashboardHelper
  # 16px single-stroke outline icons (Account Rift Admin design system, bundle.js).
  ICONS = {
    "overview"  => "M2.5 2.5h4.5v4.5h-4.5z M9 2.5h4.5v4.5H9z M2.5 9h4.5v4.5h-4.5z M9 9h4.5v4.5H9z",
    "orders"    => "M3.5 1.5h9v13l-2-1.2-2.5 1.2-2.5-1.2-2 1.2z M6 5h4 M6 8h4 M6 11h2",
    "analytics" => "M2.5 13.5h11 M4.5 11V8 M8 11V4 M11.5 11V6.5",
    "expenses"  => "M11.5 4.5V3a1 1 0 0 0-1-1H4a1.5 1.5 0 0 0-1.5 1.5V12a1.5 1.5 0 0 0 1.5 1.5h8.5a1 1 0 0 0 1-1v-7a1 1 0 0 0-1-1H4 M10.5 9h.01",
    "products"  => "M8 1.5l5.5 3v7L8 14.5l-5.5-3v-7z M2.5 4.5L8 7.5l5.5-3 M8 7.5v7",
    "games"     => "M4.5 4.5h7a3 3 0 0 1 3 3v1a3 3 0 0 1-3 3h-7a3 3 0 0 1-3-3v-1a3 3 0 0 1 3-3z M5 7v2 M4 8h2 M10.5 7.5h.01 M11.5 8.5h.01",
    "discounts" => "M12.5 3.5l-9 9 M5 3.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z M11 9.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z",
    "faq"       => "M8 1.5a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13z M6.3 6.2a1.8 1.8 0 0 1 3.4.8c0 1.2-1.7 1.5-1.7 2.5 M8 11.5h.01",
    "template"  => "M3.5 2.5h9a1 1 0 0 1 1 1v6.5a1 1 0 0 1-1 1H7l-3 2.5V11h-.5a1 1 0 0 1-1-1V3.5a1 1 0 0 1 1-1z M5 5.5h6 M5 8h4",
    "download"  => "M8 2.5v7.5 M4.5 7L8 10.5 11.5 7 M2.5 13.5h11",
    "external"  => "M9.5 2.5h4v4 M13.5 2.5l-6 6 M12 9.5v3a1 1 0 0 1-1 1H3.5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1h3",
    "more"      => "M3.5 8h.01 M8 8h.01 M12.5 8h.01",
    "search"    => "M7 2.5a4.5 4.5 0 1 1 0 9 4.5 4.5 0 0 1 0-9z M13.5 13.5l-3.3-3.3",
    "copy"      => "M7 5.5h5.5a1 1 0 0 1 1 1V12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V6.5a1 1 0 0 1 1-1z M3.5 10.5h-.5a1 1 0 0 1-1-1V3a1 1 0 0 1 1-1h5.5a1 1 0 0 1 1 1v.5",
    "trash"     => "M2.5 4h11 M6 4V2.5h4V4 M4 4l.7 9.5h6.6L12 4",
    "grip"      => "M6 4h.01 M10 4h.01 M6 8h.01 M10 8h.01 M6 12h.01 M10 12h.01",
    "plus"      => "M8 3v10 M3 8h10",
    "chevron"   => "M6 3.5L10.5 8 6 12.5",
    "chevdown"  => "M4 6l4 4 4-4",
    "left"      => "M10 3.5L5.5 8 10 12.5",
    "alert"     => "M8 2l6.5 11.5h-13z M8 6.5v3 M8 11.5h.01",
    "x"         => "M4 4l8 8 M12 4l-8 8",
    "pencil"    => "M10.5 2.5l3 3L6 13H3v-3z",
    "calendar"  => "M4 3.5h8a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5H4A1.5 1.5 0 0 1 2.5 12V5A1.5 1.5 0 0 1 4 3.5z M2.5 6.5h11 M5.5 2v3 M10.5 2v3",
    "eye"       => "M1.5 8s2.4-4.5 6.5-4.5S14.5 8 14.5 8s-2.4 4.5-6.5 4.5S1.5 8 1.5 8z M8 6a2 2 0 1 1 0 4 2 2 0 0 1 0-4z",
    "users"     => "M6 7.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z M1.5 13.5c0-2.2 2-3.5 4.5-3.5s4.5 1.3 4.5 3.5 M10.5 2.7a2.5 2.5 0 0 1 0 4.6 M12.5 10.2c1.2.5 2 1.6 2 3.3",
    "inbox"     => "M2.5 9.5l1.6-6h7.8l1.6 6v3a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1z M2.5 9.5h3l1 1.5h3l1-1.5h3",
    "check"     => "M3 8.5l3 3 7-7",
    "image"     => "M3.5 2.5h9a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-9a1 1 0 0 1 1-1z M2.5 11l3.5-3.5 3 3 2-2 2.5 2.5 M10.5 5h.01",
    "tag"       => "M2.5 2.5h5l6 6-5 5-6-6z M5 5h.01",
    "lock"      => "M4 7h8a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1z M5 7V4.5a3 3 0 0 1 6 0V7"
  }.freeze

  # A variant counts as "low" at or below this many units (product editor's Stock card only).
  LOW_STOCK = 3

  def ar_icon(name, label: nil, css: nil)
    css = ["ar-icon", ("ar-icon--dots" if name.in?(%w[more grip])), css].compact.join(" ")
    aria = label ? { label: label } : { hidden: true }
    tag.svg(tag.path(d: ICONS.fetch(name.to_s)), viewBox: "0 0 16 16", class: css, role: (label ? "img" : nil), aria: aria)
  end

  # ── Formatting ──────────────────────────────────────────────────────────────

  # The one currency format: €1,284.50
  def ar_money(cents)
    number_to_currency(cents.to_i / 100.0, unit: "€", precision: 2, delimiter: ",", separator: ".", format: "%u%n", negative_format: "-%u%n")
  end

  # One cell of the "Copy row for Excel" line. Customer text (an email may start with
  # = + -) would run as a formula when pasted, so those cells get a leading apostrophe,
  # which Excel/Sheets read as "plain text". Tabs/newlines would shift the columns.
  def excel_cell(value)
    text = value.to_s.gsub(/[\t\r\n]+/, " ").strip
    return text if text.match?(/\A-€[\d,]+\.\d{2}\z/)

    text.match?(/\A[=+\-@]/) ? "'#{text}" : text
  end

  # Tab-separated row for pasting into a spreadsheet.
  def excel_row(values)
    values.map { |value| excel_cell(value) }.join("\t")
  end

  # €5.99–€89.99 (or a single price, or an em dash when there's none).
  def ar_money_range(prices)
    prices = prices.compact
    return "—" if prices.empty?

    low, high = prices.minmax
    low == high ? ar_money(low) : "#{ar_money(low)}–#{ar_money(high)}"
  end

  # 30 Sep 2026, 06:15
  def ar_datetime(time)
    time ? time.in_time_zone.strftime("%-d %b %Y, %H:%M") : "—"
  end

  # 30 Sep 2026
  def ar_date(time)
    time ? time.in_time_zone.strftime("%-d %b %Y") : "—"
  end

  def ar_date_range(from, to)
    from == to ? ar_date(from) : "#{ar_date(from)} – #{ar_date(to)}"
  end

  # "2 hours ago", with the absolute date on hover.
  def ar_ago(time)
    return "—" unless time

    tag.time("#{time_ago_in_words(time)} ago", datetime: time.iso8601, title: ar_datetime(time))
  end

  # Display name for a game slug ("dokkan" → "DBZ Dokkan Battle").
  def ar_game_name(slug)
    return "Any game" if slug.blank?

    navigation_games.find { |game| game.name == slug }&.official_name || slug
  end

  # ── Shell ───────────────────────────────────────────────────────────────────

  NAV_COUNTS_SQL = <<~SQL.squish.freeze
    SELECT
      (SELECT COUNT(*) FROM products) AS products,
      (SELECT COUNT(*) FROM games) AS games,
      (SELECT COUNT(*) FROM discounts) AS discounts,
      (SELECT COUNT(*) FROM faqs) AS faqs,
      (SELECT COUNT(*) FROM response_templates) AS response_templates
  SQL

  # Sidebar counts: one query per request (memoized), so every admin page pays once.
  def admin_nav_counts
    @admin_nav_counts ||= ActiveRecord::Base.connection.select_one(NAV_COUNTS_SQL)
      .to_h.transform_keys(&:to_sym).transform_values(&:to_i)
  end

  def admin_section
    case controller_name
    when "dashboard"
      case action_name
      when "index" then :overview
      when "orders_index", "order_show" then :orders
      when "products_index" then :products
      when "games_index" then :games
      when "discount_index" then :discounts
      when "faq_index" then :faqs
      when "response_templates_index" then :response_templates
      when "expenses_index", "expense_show" then :expenses
      else :analytics
      end
    when "products" then :products
    when "games" then :games
    when "discounts" then :discounts
    when "faqs" then :faqs
    when "response_templates" then :response_templates
    when "expenses", "recurring_expenses" then :expenses
    when "orders" then :orders
    when "two_factors" then :two_factor
    end
  end

  def admin_nav_link(label, path, icon:, current: false, count: nil)
    link_to path, class: "ar-side__item", aria: { current: (current ? "page" : nil) } do
      safe_join([
        ar_icon(icon),
        label,
        (tag.span(count, class: "count") if count)
      ].compact)
    end
  end

  # ── Components ─────────────────────────────────────────────────────────────

  def ar_status_badge(status, label = nil)
    tag.span(label || status.to_s.humanize, class: "ar-badge ar-badge--#{status.to_s.parameterize(separator: '_')}")
  end

  # [badge key, label] for a discount: Active · Used up · Expired
  def ar_discount_state(discount)
    if discount.expired? then [ "expired", "Expired" ]
    elsif !discount.remaining.positive? then [ "usedup", "Used up" ]
    else [ "active", "Active" ]
    end
  end

  def ar_sale_state(product)
    return unless product.sale_percentage_in_database.positive?

    product.sale_ends_on_in_database&.past? ? [ "closed", "Ended" ] : [ "active", "On sale" ]
  end

  def ar_expense_state(expense)
    if expense.spent_on.future? then [ "pending", "Not started" ]
    elsif expense.ends_on.past? then [ "closed", "Ended" ]
    else [ "active", "Running" ]
    end
  end

  # "0 of 10 used" with a small neutral bar (SVG: the CSP blocks style attributes).
  def ar_usage(used, total)
    share = total.to_i.positive? ? (used.to_f / total * 100).clamp(0, 100).round(1) : 0
    bar = tag.svg(viewBox: "0 0 100 4", preserveAspectRatio: "none", aria: { hidden: true }) do
      tag.rect(x: 0, y: 0, width: 100, height: 4, rx: 2, class: "track") +
        tag.rect(x: 0, y: 0, width: share, height: 4, rx: 2, class: "fill")
    end
    tag.div(class: "ar-usage") { bar + tag.span("#{used} of #{total} used", class: "ar-num") }
  end

  # ⋯ row menu. Yields; put .ar-menu__item links/button_to's inside.
  def ar_row_menu(label: "More actions", &block)
    tag.details(class: "ar-menu-wrap", data: { controller: "menu", action: "toggle->menu#toggled" }) do
      tag.summary(class: "ar-btn ar-btn--ghost ar-btn--icon ar-btn--sm", aria: { label: label }) { ar_icon("more") } +
        tag.div(class: "ar-menu", role: "menu", &block)
    end
  end

  # "Delete…" item for a row menu, confirmed in the dialog that names the item.
  def ar_menu_delete(label, path, confirm_title:, confirm_body:, confirm_button: label)
    button_to path, method: :delete, class: "ar-menu__item ar-menu__item--danger", form_class: "ar-inline-form",
              data: { turbo_confirm: confirm_title, confirm_body: confirm_body, confirm_button: confirm_button } do
      ar_icon("trash") + "#{label}…"
    end
  end

  # Table footer: "Showing 1–25 of 54" left, pages right.
  def ar_pager(pagy)
    return if pagy.nil? || pagy.count.zero?

    pages = ar_page_series(pagy.page, pagy.last).map do |page|
      if page == :gap
        tag.span("…", class: "ar-pager__gap")
      elsif page == pagy.page
        tag.span(page, class: "ar-pager__page", aria: { current: "page" })
      else
        link_to page, pagy.page_url(page), class: "ar-pager__page"
      end
    end

    prev_link = if pagy.previous
      link_to(ar_icon("left"), pagy.page_url(:previous), class: "ar-pager__page", aria: { label: "Previous page" })
    else
      tag.span(ar_icon("left"), class: "ar-pager__page", aria: { disabled: true, label: "Previous page" })
    end
    next_link = if pagy.next
      link_to(ar_icon("chevron"), pagy.page_url(:next), class: "ar-pager__page", aria: { label: "Next page" })
    else
      tag.span(ar_icon("chevron"), class: "ar-pager__page", aria: { disabled: true, label: "Next page" })
    end

    tag.div(class: "ar-pager") do
      tag.span { safe_join([ "Showing ", tag.span("#{pagy.from}–#{pagy.to}", class: "ar-num"), " of ", tag.span(number_with_delimiter(pagy.count), class: "ar-num") ]) } +
        tag.nav(class: "ar-pager__pages", aria: { label: "Pages" }) { safe_join([ prev_link, *pages, next_link ]) }
    end
  end

  # Page numbers with :gap, at most 7 slots: [1, :gap, 4, 5, 6, :gap, 12]
  def ar_page_series(page, last)
    return (1..last).to_a if last <= 7

    middle = [[page - 1, 2].max, [page + 1, last - 1].min]
    middle = [2, 4] if page <= 3
    middle = [last - 3, last - 1] if page >= last - 2
    series = [1]
    series << :gap if middle.first > 2
    series.concat((middle.first..middle.last).to_a)
    series << :gap if middle.last < last - 1
    series << last
  end

  # Hidden _destroy checkbox + trash/undo button (remove-row controller strikes the row
  # through until the form is saved).
  def ar_remove_toggle(form, label:)
    safe_join([
      form.check_box(:_destroy, class: "ar-destroy-flag", data: { remove_row_target: "flag" }),
      tag.button(type: "button", class: "ar-btn ar-btn--ghost ar-btn--icon ar-btn--sm",
                 aria: { label: label }, title: label,
                 data: { action: "remove-row#toggle", remove_row_target: "button" }) { ar_icon("trash") }
    ])
  end

  # ── Stats ───────────────────────────────────────────────────────────────────

  # "▲ 12% vs previous 7 days"
  def ar_delta(current, previous, period_label)
    current  = current.to_f
    previous = previous.to_f
    return "No change vs previous #{period_label}" if current.zero? && previous.zero?
    return safe_join([ tag.b("New", class: "up"), " vs previous #{period_label}" ]) if previous.zero?

    change = ((current - previous) / previous * 100).round
    return "No change vs previous #{period_label}" if change.zero?

    arrow = change.positive? ? "▲" : "▼"
    safe_join([ tag.b("#{arrow} #{change.abs}%", class: (change.positive? ? "up" : "down")), " vs previous #{period_label}" ])
  end

  def ar_revenue_breakdown(net, fees, costs, awaiting: 0)
    before = net.to_i + fees.to_i + costs.to_i
    lines = [ "Revenue: #{ar_money(net)}", "Before fees#{' and costs' if costs.to_i.positive?}: #{ar_money(before)}", "Stripe fees: #{ar_money(fees)}" ]
    lines << "Additional costs: #{ar_money(costs)}" if costs.to_i.positive?
    lines << "Fee not known yet: #{pluralize(awaiting, 'order')}" if awaiting.positive?
    lines.join("\n")
  end

  def ar_revenue_stat(net, fees, costs, awaiting:, &block)
    text = ar_revenue_breakdown(net, fees, costs, awaiting: awaiting)

    tag.div(class: "ar-stat ar-stat--tip", tabindex: "0", aria: { label: text.tr("\n", " · ") },
            data: {
              controller: "analytics-chart",
              chart_tooltip: text,
              action: "pointermove->analytics-chart#show pointerleave->analytics-chart#hide focusin->analytics-chart#show focusout->analytics-chart#hide"
            }) do
      safe_join([
        tag.div("Revenue", class: "ar-stat__label"),
        tag.div(ar_money(net), class: "ar-stat__value"),
        (capture(&block) if block),
        tag.div(class: "ar-tip", role: "status", hidden: true, data: { analytics_chart_target: "tooltip" })
      ].compact)
    end
  end

  # Tiny line + area for a stat card.
  def ar_sparkline(values)
    values = values.map(&:to_f)
    values = [0, 0] if values.size < 2
    max = values.max
    step = 200.0 / (values.size - 1)
    points = values.each_with_index.map do |value, index|
      y = max.positive? ? 26 - ([ value, 0 ].max / max * 22) : 26
      "#{(index * step).round(1)} #{y.round(1)}"
    end
    line = "M#{points.join(' L')}"

    tag.svg(class: "ar-stat__spark", viewBox: "0 0 200 28", preserveAspectRatio: "none", aria: { hidden: true }) do
      (max.positive? ? tag.path(class: "area", d: "#{line} L200 28 L0 28Z") : "".html_safe) + tag.path(class: "line", d: line)
    end
  end

  # ── Analytics charts ────────────────────────────────────────────────────────
  CHART_WIDTH  = 940
  CHART_HEIGHT = 210

  def visitors_chart(series)
    analytics_line_chart(
      series,
      value_key: :uniques,
      empty_message: "No traffic recorded in this period.",
      aria_label: "Unique visitors over time"
    ) do |point|
      "#{pluralize(number_with_delimiter(point[:uniques]), 'visitor')}\n#{analytics_date_label(point)}\nUnique visitors: #{number_with_delimiter(point[:uniques])}"
    end
  end

  def sales_chart(series)
    analytics_line_chart(
      series,
      value_key: :revenue_cents,
      empty_message: "No sales recorded in this period.",
      aria_label: "Sales revenue over time",
      money: true
    ) do |point|
      "#{ar_money(point[:revenue_cents])}\n#{analytics_date_label(point)}\nSales: #{number_with_delimiter(point[:sales])}\n#{ar_revenue_breakdown(point[:revenue_cents], point[:fee_cents], point[:cost_cents])}"
    end
  end

  def analytics_date_label(point)
    date = point[:start].strftime("%A, %-d %b %Y")
    @granularity == "hour" ? "#{date}, #{point[:start].strftime('%H:00')}" : date
  end

  # Round axis steps (1, 2, 5 × 10^n) with a little headroom: a peak of 1 → 0–2, not 0–4.
  def nice_axis(peak, integer: true)
    peak = peak.to_f
    return [ 1, 2 ] if peak <= 0

    raw = peak * 1.1 / 4
    magnitude = 10**Math.log10(raw).floor
    step = [ 1, 2, 5, 10 ].map { |m| m * magnitude }.find { |s| s >= raw }
    step = [ step, 1 ].max if integer
    [ step, (peak * 1.1 / step).ceil.clamp(1, 8) ]
  end

  def analytics_line_chart(series, value_key:, empty_message:, aria_label:, money: false)
    return tag.div(tag.p(empty_message), class: "ar-empty") if series.blank?

    pad_l, pad_r, pad_t, pad_b = 60, 20, 20, 30
    plot_w = CHART_WIDTH - pad_l - pad_r
    plot_h = CHART_HEIGHT - pad_t - pad_b
    bottom = pad_t + plot_h

    value_for = ->(point) { money ? point[value_key].to_f / 100 : point[value_key].to_f }
    step, steps = nice_axis(series.map { |point| value_for.call(point) }.max, integer: true)
    top = step * steps
    count = series.size
    step_x = count > 1 ? plot_w.to_f / (count - 1) : 0

    x_at = ->(index) { (pad_l + (count > 1 ? index * step_x : plot_w / 2.0)).round(1) }
    y_at = ->(point) { (bottom - [ value_for.call(point), 0 ].max / top * plot_h).round(1) }
    axis = ->(value) { money ? "€#{number_with_delimiter(value.round)}" : number_with_delimiter(value.round) }

    grid = (0..steps).map do |i|
      y = (bottom - plot_h * i.to_f / steps).round(1)
      tag.line(x1: pad_l, x2: CHART_WIDTH - pad_r, y1: y, y2: y)
    end
    y_labels = (0..steps).map do |i|
      y = (bottom - plot_h * i.to_f / steps).round(1)
      tag.text(axis.call(step * i), x: pad_l - 12, y: y + 4, "text-anchor" => "end")
    end

    label_every = [ (count / 6.0).ceil, 1 ].max
    x_labels = series.each_with_index.filter_map do |point, index|
      last = index == count - 1
      next unless (index % label_every).zero? || last
      next if !last && index.positive? && (count - 1 - index) < label_every / 2.0 # keep clear of the last label

      anchor = if index.zero? then "start" elsif index == count - 1 then "end" else "middle" end
      tag.text(@granularity == "hour" ? point[:label] : point[:start].strftime("%-d %b"),
               x: x_at.call(index), y: CHART_HEIGHT - 8, "text-anchor" => anchor)
    end

    coords = series.each_with_index.map { |point, index| "#{x_at.call(index)} #{y_at.call(point)}" }
    line = "M#{coords.join(' L')}"
    area = "#{line} L#{x_at.call(count - 1)} #{bottom} L#{x_at.call(0)} #{bottom} Z"

    hits = series.each_with_index.map do |point, index|
      left  = index.zero? ? pad_l : (x_at.call(index - 1) + x_at.call(index)) / 2.0
      right = index == count - 1 ? CHART_WIDTH - pad_r : (x_at.call(index) + x_at.call(index + 1)) / 2.0
      text = yield(point)

      tag.rect(x: left.round(1), y: pad_t, width: (right - left).round(1), height: plot_h, class: "hit",
               tabindex: "0", aria: { label: text.tr("\n", " · ") }, data: { chart_tooltip: text }) +
        tag.circle(class: "pt", cx: x_at.call(index), cy: y_at.call(point), r: 4)
    end

    chart = tag.svg(viewBox: "0 0 #{CHART_WIDTH} #{CHART_HEIGHT}", class: "ar-chart", role: "img", aria: { label: aria_label }) do
      safe_join([
        tag.g(safe_join(grid), class: "grid"),
        tag.g(safe_join(y_labels + x_labels), class: "axis"),
        tag.path(class: "area", d: area),
        tag.path(class: "line", d: line),
        *hits
      ])
    end

    tag.div(class: "ar-chart-wrap",
            data: {
              controller: "analytics-chart",
              action: "pointermove->analytics-chart#show pointerleave->analytics-chart#hide focusin->analytics-chart#show focusout->analytics-chart#hide"
            }) do
      tag.div(class: "ar-tip", role: "status", aria: { live: "polite" }, hidden: true, data: { analytics_chart_target: "tooltip" }) + chart
    end
  end

  # Ranked breakdown: label over a neutral bar, value, share.
  def breakdown_card(title, rows, blank: "No data for this period.")
    max   = rows.map { |_, count| count }.max.to_i
    total = rows.sum { |_, count| count }

    body =
      if rows.empty?
        tag.p(blank, class: "ar-help")
      else
        tag.div(class: "ar-bars") do
          safe_join(rows.map do |label, count|
            share   = max.positive? ? (count.to_f / max * 100).round(1) : 0
            percent = total.positive? ? (count.to_f / total * 100).round : 0

            tag.div(class: "ar-bars__row") do
              safe_join([
                tag.div(class: "name") do
                  # SVG width (not a style attribute) so the bar survives the CSP.
                  tag.svg(viewBox: "0 0 100 10", preserveAspectRatio: "none", aria: { hidden: true }) {
                    tag.rect(x: 0, y: 0, width: share, height: 10, rx: 0.8)
                  } + tag.span(label.to_s, title: label.to_s)
                end,
                tag.span(number_with_delimiter(count), class: "val"),
                tag.span("#{percent}%", class: "pct")
              ])
            end
          end)
        end
      end

    tag.div(class: "ar-card") do
      tag.div(class: "ar-card__head") { tag.h2(title, class: "ar-card__title") } +
        tag.div(class: "ar-card__body") { body }
    end
  end
end
