# One row per visitor per visit window. Deliberately minimal (country, OS, device type, landing page,
# anonymous visitor token) — see config/initializers/ahoy.rb.
class Ahoy::Visit < ApplicationRecord
  self.table_name = "ahoy_visits"

  has_many :events, class_name: "Ahoy::Event"
  belongs_to :user, optional: true
end
