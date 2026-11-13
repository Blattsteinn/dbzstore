require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "a new user is not an admin" do
    user = User.create!(email: "someone@example.com", password: "password")

    assert_not user.admin?
  end

  test "email and a password of at least 6 characters are required" do
    assert_not User.new(email: "", password: "password").valid?
    assert_not User.new(email: "not-an-email", password: "password").valid?
    assert_not User.new(email: "someone@example.com", password: "12345").valid?
    assert User.new(email: "someone@example.com", password: "123456").valid?
  end

  test "the email is unique, whatever the case" do
    User.create!(email: "someone@example.com", password: "password")

    assert_not User.new(email: "SOMEONE@example.com", password: "password").valid?
  end

  test "the password is stored hashed" do
    user = User.create!(email: "someone@example.com", password: "password")

    assert_not_equal "password", user.encrypted_password
    assert user.valid_password?("password")
    assert_not user.valid_password?("wrong")
  end

  test "deleting a user keeps their orders" do
    user = User.create!(email: "someone@example.com", password: "password")
    order = Order.create!(email: "buyer@example.com", user: user)

    user.destroy

    assert_nil order.reload.user_id
  end
end
