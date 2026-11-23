# A limited-time in-game event shown on one game's page (/:game/products):
# a festival heading over the accounts and a countdown in the hero.
# Defined here in code — add/replace an entry for the next event.
class Festival < Data.define(:game_name, :name, :starts_at, :ends_at)
    JST = ActiveSupport::TimeZone["Asia/Tokyo"]

    ALL = [
        new(game_name: "legends", name: "Legends Festival 2026",
            starts_at: JST.parse("2026-11-21 12:00"), ends_at: JST.parse("2027-01-30 15:00"))
    ].freeze

    # The festival running for this game right now, or nil.
    def self.active_for(game_name, now: Time.current)
        ALL.find { |festival| festival.game_name == game_name && festival.running?(now) }
    end

    def running?(now = Time.current)
        now >= starts_at && now < ends_at
    end

    # [days, hours, minutes, seconds] until it ends (all 0 once it has).
    def time_left(now = Time.current)
        seconds = [(ends_at - now).to_i, 0].max
        [seconds / 86_400, seconds / 3600 % 24, seconds / 60 % 60, seconds % 60]
    end

    # "2026/11/21 12:00 (JST)", as the game announces it.
    def self.jst(time)
        "#{time.in_time_zone(JST).strftime('%Y/%-m/%-d %H:%M')} (JST)"
    end
end
