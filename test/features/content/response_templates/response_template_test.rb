require "test_helper"

class ResponseTemplateTest < ActiveSupport::TestCase
  test "a title and a text are both required" do
    assert ResponseTemplate.new(title: "Delay", text: "Sorry for the wait.").valid?

    without_text = ResponseTemplate.new(title: "Delay", text: " ")
    assert_not without_text.valid?
    assert without_text.errors[:text].any?

    without_title = ResponseTemplate.new(title: "", text: "Sorry for the wait.")
    assert_not without_title.valid?
    assert without_title.errors[:title].any?
  end
end
