require "test_helper"

class ToSelfMailerTest < ActionMailer::TestCase
  test "unmatched_payment tells the owner which Stripe session to refund or fulfill" do
    mail = ToSelfMailer.unmatched_payment("cs_lost", "lost@example.com", 3999, "eur")

    assert_equal [ ToSelfMailer::OWNER_EMAIL ], mail.to
    assert_includes mail.subject, "cs_lost"
    assert_includes mail.body.encoded, "lost@example.com"
    assert_includes mail.body.encoded, "39.99 EUR"
  end

  test "unmatched_payment copes with a session missing optional details" do
    mail = ToSelfMailer.unmatched_payment("cs_bare")

    assert_includes mail.body.encoded, "unknown (see Stripe)"
  end
end
