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

  # Inline, dependency-free SVG line chart of visits + unique visitors per bucket.
  def visitors_chart(series)
    return tag.div("No traffic recorded in this period.", class: "empty-state") if series.blank?

    pad_l, pad_r, pad_t, pad_b = 44, 18, 16, 46
    plot_w = CHART_WIDTH - pad_l - pad_r
    plot_h = CHART_HEIGHT - pad_t - pad_b

    peak     = [ series.map { |point| point[:visits] }, series.map { |point| point[:uniques] } ].flatten.max.to_i
    nice_max = [ (peak / 4.0).ceil * 4, 4 ].max
    count    = series.size
    step_x   = count > 1 ? plot_w.to_f / (count - 1) : 0

    x_at = ->(index) { pad_l + (count > 1 ? index * step_x : plot_w / 2.0) }
    y_at = ->(value) { pad_t + plot_h - (value.to_f / nice_max * plot_h) }

    grid = 0.upto(4).flat_map do |i|
      value = nice_max * i / 4
      y     = (pad_t + plot_h - (plot_h * i / 4.0)).round(1)

      [
        tag.line(x1: pad_l, y1: y, x2: CHART_WIDTH - pad_r, y2: y, class: "chart-grid"),
        # Rails' tag builder does not dasherize keys, so use the literal SVG attribute name.
        tag.text(x: pad_l - 8, y: y + 4, class: "chart-axis-label", "text-anchor" => "end") { value.to_s }
      ]
    end

    label_every = [ (count / 8.0).ceil, 1 ].max
    x_labels = series.each_with_index.filter_map do |point, index|
      next unless (index % label_every).zero? || index == count - 1

      # Anchor the edge labels inward so they don't get clipped by the viewBox.
      anchor = if index.zero? then "start" elsif index == count - 1 then "end" else "middle" end

      tag.text(x: x_at.call(index).round(1), y: CHART_HEIGHT - pad_b + 18,
               class: "chart-axis-label", "text-anchor" => anchor) { point[:label] }
    end

    plots = [
      { key: :visits,  line: "chart-line--visits",  dot: "chart-dot--visits" },
      { key: :uniques, line: "chart-line--uniques", dot: "chart-dot--uniques" }
    ].map do |meta|
      points = series.each_with_index.map do |point, index|
        "#{x_at.call(index).round(1)},#{y_at.call(point[meta[:key]]).round(1)}"
      end

      dots = series.each_with_index.map do |point, index|
        tag.circle(cx: x_at.call(index).round(1), cy: y_at.call(point[meta[:key]]).round(1),
                   r: 2.5, class: "chart-dot #{meta[:dot]}")
      end

      tag.polyline(points: points.join(" "), class: "chart-line #{meta[:line]}", fill: "none") +
        safe_join(dots)
    end

    tag.svg(
      viewBox: "0 0 #{CHART_WIDTH} #{CHART_HEIGHT}",
      class: "visitors-chart",
      role: "img",
      aria: { label: "Visits and unique visitors over time" },
      preserveAspectRatio: "xMidYMid meet"
    ) { safe_join(grid + plots + x_labels) }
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
