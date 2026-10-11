module DashboardHelper
  CHART_WIDTH  = 760
  CHART_HEIGHT = 240

  # Signed percentage change badge comparing a metric with the previous period.
  def comparison_badge(current, previous)
    current  = current.to_f
    previous = previous.to_f

    if previous.zero?
      return tag.span("—", class: "delta-badge delta-flat") if current.zero?

      return tag.span("New", class: "delta-badge delta-new")
    end

    change = (current - previous) / previous * 100
    rounded = change.round(1)

    if rounded.zero?
      tag.span("0%", class: "delta-badge delta-flat")
    elsif rounded.positive?
      tag.span("+#{rounded}%", class: "delta-badge delta-up")
    else
      tag.span("#{rounded}%", class: "delta-badge delta-down")
    end
  end

  # Inline, dependency-free SVG line charts with a native tooltip for each bucket.
  def visitors_chart(series)
    analytics_line_chart(
      series,
      value_key: :uniques,
      empty_message: "No traffic recorded in this period.",
      aria_label: "Unique visitors over time"
    ) do |point|
      "#{analytics_date_label(point)}\nUnique visitors: #{number_with_delimiter(point[:uniques])}"
    end
  end

  def sales_chart(series)
    analytics_line_chart(
      series,
      value_key: :revenue_cents,
      empty_message: "No sales recorded in this period.",
      aria_label: "Sales revenue over time",
      axis_formatter: ->(value) { "#{number_with_precision(value, precision: 0)} €" }
    ) do |point|
      revenue = number_with_precision(point[:revenue_cents].to_f / 100, precision: 2)
      "#{analytics_date_label(point)}\nSales: #{number_with_delimiter(point[:sales])}\nRevenue: #{revenue} €"
    end
  end

  def analytics_date_label(point)
    date = point[:start].strftime("%A, %B %-d, %Y")
    @granularity == "hour" ? "#{date} at #{point[:start].strftime('%H:00')}" : date
  end

  def analytics_line_chart(series, value_key:, empty_message:, aria_label:, axis_formatter: nil)
    return tag.div(empty_message, class: "empty-state") if series.blank?

    pad_l, pad_r, pad_t, pad_b = 44, 18, 16, 46
    plot_w = CHART_WIDTH - pad_l - pad_r
    plot_h = CHART_HEIGHT - pad_t - pad_b

    axis_formatter ||= ->(value) { number_with_delimiter(value.to_i) }
    value_for = ->(point) { value_key == :revenue_cents ? point[value_key].to_f / 100 : point[value_key].to_f }
    peak     = series.map { |point| value_for.call(point) }.max.to_f
    nice_max = [ (peak / 4.0).ceil * 4, 4 ].max
    count    = series.size
    step_x   = count > 1 ? plot_w.to_f / (count - 1) : 0

    x_at = ->(index) { pad_l + (count > 1 ? index * step_x : plot_w / 2.0) }
    y_at = ->(value) { pad_t + plot_h - (value_for.call(value) / nice_max * plot_h) }

    grid = 0.upto(4).flat_map do |i|
      value = nice_max * i / 4.0
      y     = (pad_t + plot_h - (plot_h * i / 4.0)).round(1)

      [
        tag.line(x1: pad_l, y1: y, x2: CHART_WIDTH - pad_r, y2: y, class: "chart-grid"),
        tag.text(x: pad_l - 8, y: y + 4, class: "chart-axis-label", "text-anchor" => "end") { axis_formatter.call(value) }
      ]
    end

    label_every = [ (count / 8.0).ceil, 1 ].max
    x_labels = series.each_with_index.filter_map do |point, index|
      next unless (index % label_every).zero? || index == count - 1

      # Anchor the edge labels inward so they don't get clipped by the viewBox.
      anchor = if index.zero? then "start" elsif index == count - 1 then "end" else "middle" end

      tag.text(x: x_at.call(index).round(1), y: CHART_HEIGHT - pad_b + 18,
               class: "chart-axis-label", "text-anchor" => anchor,
               data: { chart_tooltip: yield(point) }) { point[:label] }
    end

    points = series.each_with_index.map do |point, index|
      "#{x_at.call(index).round(1)},#{y_at.call(point).round(1)}"
    end

    hover_targets = series.each_with_index.map do |point, index|
      left = index.zero? ? pad_l : (x_at.call(index - 1) + x_at.call(index)) / 2.0
      right = index == count - 1 ? CHART_WIDTH - pad_r : (x_at.call(index) + x_at.call(index + 1)) / 2.0

      tag.rect(x: left.round(1), y: pad_t, width: (right - left).round(1), height: plot_h,
               class: "chart-hover-target", fill: "transparent",
               data: { chart_tooltip: yield(point) },
               "aria-label" => yield(point), tabindex: "0")
    end

    chart_key = value_key.to_s.tr("_", "-")
    dots = series.each_with_index.map do |point, index|
      tag.circle(cx: x_at.call(index).round(1), cy: y_at.call(point).round(1),
                 r: 4, class: "chart-dot chart-dot--#{chart_key}",
                 data: { chart_tooltip: yield(point) })
    end

    plot = tag.polyline(points: points.join(" "), class: "chart-line chart-line--#{chart_key}", fill: "none") +
      safe_join(dots)

    chart = tag.svg(
      viewBox: "0 0 #{CHART_WIDTH} #{CHART_HEIGHT}",
      class: "analytics-chart",
      role: "img",
      aria: { label: aria_label },
      preserveAspectRatio: "xMidYMid meet"
    ) { safe_join(grid + [plot] + hover_targets + x_labels) }

    tag.div(class: "analytics-chart-wrap",
            data: {
              controller: "analytics-chart",
              action: "pointermove->analytics-chart#show pointerleave->analytics-chart#hide focusin->analytics-chart#show focusout->analytics-chart#hide"
            }) do
      safe_join([
        tag.div(class: "analytics-chart-tooltip", role: "status", aria: { live: "polite" }, hidden: true,
                data: { analytics_chart_target: "tooltip" }),
        chart
      ])
    end
  end

  # Card with a rank / label / count / share-bar breakdown table.
  def breakdown_card(title, rows, blank: "No data for this period.")
    max   = rows.map { |_, count| count }.max.to_i
    total = rows.sum { |_, count| count }

    body =
      if rows.empty?
        tag.p(blank, class: "empty-state")
      else
        tag.table(class: "dash-table breakdown-table") do
          tag.tbody do
            safe_join(rows.map do |label, count|
              share   = max.positive? ? (count.to_f / max * 100).round(1) : 0
              percent = total.positive? ? (count.to_f / total * 100).round : 0

              tag.tr do
                safe_join([
                  tag.td(class: "breakdown-label") { tag.span(label.to_s, class: "cell-truncate", title: label.to_s) },
                  tag.td(class: "breakdown-bar-cell") do
                    # SVG (not an inline style attribute) so the width survives the app's CSP.
                    tag.svg(class: "breakdown-bar", viewBox: "0 0 100 6", preserveAspectRatio: "none",
                            role: "img", aria: { label: "#{share}%" }) do
                      tag.rect(x: 0, y: 0, width: [ share, 2 ].max, height: 6, rx: 3, class: "breakdown-bar-fill")
                    end
                  end,
                  tag.td(class: "breakdown-count") { tag.strong(count.to_s) + tag.span("#{percent}%", class: "breakdown-percent") }
                ])
              end
            end)
          end
        end
      end

    tag.div(class: "dashboard-card") do
      safe_join([
        tag.div(class: "card-header") { tag.h3(title) },
        tag.div(class: "card-body breakdown-body") { body }
      ])
    end
  end
end
