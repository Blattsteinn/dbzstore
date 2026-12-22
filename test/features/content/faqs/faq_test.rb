require "test_helper"

class FaqTest < ActiveSupport::TestCase
  test "a question and an answer are both required" do
    assert Faq.new(question: "How long does delivery take?", answer: "Up to 10 hours.").valid?

    without_answer = Faq.new(question: "How long does delivery take?", answer: " ")
    assert_not without_answer.valid?
    assert without_answer.errors[:answer].any?

    without_question = Faq.new(question: "", answer: "Up to 10 hours.")
    assert_not without_question.valid?
    assert without_question.errors[:question].any?
  end
end
