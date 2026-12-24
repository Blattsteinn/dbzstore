require "test_helper"

class ResponseTemplatesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @template = ResponseTemplate.create!(title: "Delay", text: "Sorry for the wait.")
  end

  def sign_in_as_admin
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  def assert_every_action_redirects_to(path)
    attributes = { response_template: { title: "Changed", text: "Changed text." } }

    assert_no_difference "ResponseTemplate.count" do
      get new_response_template_url
      assert_redirected_to path
      post response_templates_url, params: attributes
      assert_redirected_to path
      get edit_response_template_url(@template)
      assert_redirected_to path
      patch response_template_url(@template), params: attributes
      assert_redirected_to path
      delete response_template_url(@template)
      assert_redirected_to path
    end
    assert_equal "Delay", @template.reload.title
  end

  test "every action redirects unauthenticated visitors to sign in" do
    assert_every_action_redirects_to new_user_session_path
  end

  test "every action blocks non-admin users" do
    sign_in User.create!(email: "user@example.com", password: "password123")
    assert_every_action_redirects_to root_path
  end

  test "admin can open the new and edit forms" do
    sign_in_as_admin

    get new_response_template_url
    assert_response :ok

    get edit_response_template_url(@template)
    assert_response :ok
    assert_select "textarea[name='response_template[text]']", text: "Sorry for the wait."
  end

  test "admin can create a template" do
    sign_in_as_admin

    assert_difference "ResponseTemplate.count", 1 do
      post response_templates_url, params: { response_template: { title: "Refund", text: "Your refund is on its way." } }
    end

    assert_redirected_to dashboard_response_templates_url
    assert_equal "Your refund is on its way.", ResponseTemplate.find_by!(title: "Refund").text
  end

  test "create with invalid params re-renders the new form" do
    sign_in_as_admin

    assert_no_difference "ResponseTemplate.count" do
      post response_templates_url, params: { response_template: { title: "", text: "" } }
    end

    assert_response :unprocessable_entity
  end

  test "admin can update a template" do
    sign_in_as_admin
    patch response_template_url(@template), params: { response_template: { title: "Changed", text: "Changed text." } }

    assert_redirected_to dashboard_response_templates_url
    assert_equal [ "Changed", "Changed text." ], @template.reload.values_at(:title, :text)
  end

  test "update with invalid params re-renders the edit form" do
    sign_in_as_admin
    patch response_template_url(@template), params: { response_template: { title: "", text: "" } }

    assert_response :unprocessable_entity
    assert_equal "Delay", @template.reload.title
  end

  test "admin can delete a template" do
    sign_in_as_admin

    assert_difference "ResponseTemplate.count", -1 do
      delete response_template_url(@template)
    end

    assert_redirected_to dashboard_response_templates_url
  end
end
