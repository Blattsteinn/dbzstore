require "test_helper"

class PrunePersonalDataJobTest < ActiveJob::TestCase
  def visit(ip:, started_at:, **attrs)
    Ahoy::Visit.create!(visitor_token: SecureRandom.uuid, visit_token: SecureRandom.uuid,
                        ip: ip, started_at: started_at, **attrs)
  end

  test "masks IPs and drops city-level location on visits older than the retention window" do
    old = visit(ip: "109.118.40.22", started_at: 31.days.ago, country: "Italy", city: "Rome",
                region: "Lazio", latitude: 41.9, longitude: 12.5)

    PrunePersonalDataJob.perform_now

    old.reload
    assert_equal "109.118.40.0", old.ip
    assert_equal "Italy", old.country
    assert_nil old.city
    assert_nil old.region
    assert_nil old.latitude
    assert_nil old.longitude
  end

  test "masks IPv6 addresses to /48" do
    old = visit(ip: "2001:db8:85a3::8a2e:370:7334", started_at: 31.days.ago)

    PrunePersonalDataJob.perform_now

    assert_equal "2001:db8:85a3::", old.reload.ip
  end

  test "keeps full IPs inside the retention window" do
    recent = visit(ip: "109.118.40.22", started_at: 5.days.ago, city: "Rome")

    PrunePersonalDataJob.perform_now

    assert_equal "109.118.40.22", recent.reload.ip
    assert_equal "Rome", recent.city
  end

  test "clears a stored value that is not an IP instead of failing" do
    junk = visit(ip: "not-an-ip", started_at: 31.days.ago)

    PrunePersonalDataJob.perform_now

    assert_nil junk.reload.ip
  end
end
