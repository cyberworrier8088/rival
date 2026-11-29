require "test_helper"

class UserTest < ActiveSupport::TestCase
  teardown { ENV.delete("ADMIN_IDS") }

  test "first sign in creates the user from the claims" do
    user = User.sign_in_from_claims!(
      "sub" => "ident!new", "email" => "new@example.com", "email_verified" => true,
      "given_name" => "Ada", "family_name" => "Lovelace", "nickname" => "Ada",
      "slack_id" => "U123", "verification_status" => "verified", "ysws_eligible" => true,
      "iss" => "ignored", "aud" => "ignored"
    )

    assert user.persisted?
    assert_equal [ "ident!new", "new@example.com", true, "Ada", "Lovelace", "U123", "verified", true ],
                 user.values_at(:hca_id, :email, :email_verified, :first_name, :last_name, :slack_id, :verification_status, :ysws_eligible)
    assert_equal "Ada Lovelace", user.name
    assert_equal [], user.granted_roles
    assert_in_delta Time.current, user.last_signed_in_at, 5
  end

  test "later sign ins update the same user without blanking missing claims" do
    user = users(:fiona)

    assert_no_difference -> { User.count } do
      User.sign_in_from_claims!("sub" => "ident!fiona", "email" => "fiona@new.example", "slack_id" => nil)
    end

    user.reload
    assert_equal "fiona@new.example", user.email
    assert_equal "Hackworth", user.last_name
    assert user.ysws_eligible
  end

  test "ADMIN_IDS grants admin on sign in" do
    ENV["ADMIN_IDS"] = "ident!x, ident!fiona"

    assert User.sign_in_from_claims!("sub" => "ident!fiona").admin?
    assert_not User.sign_in_from_claims!("sub" => "ident!someone").admin?
  end

  test "roles" do
    assert users(:boss).admin?
    assert_not users(:fiona).admin?
    assert_equal [ users(:boss) ], User.admins.to_a

    users(:fiona).grant_role!(:admin)
    users(:fiona).grant_role!(:admin)
    assert_equal [ "admin" ], users(:fiona).reload.granted_roles
  end

  test "only known roles can be granted" do
    user = users(:fiona)
    user.granted_roles = [ "superuser" ]

    assert_not user.valid?
    assert_includes user.errors[:granted_roles].first, "superuser"
  end

  test "hca_id is required and unique" do
    assert_not User.new.valid?
    assert_raises(ActiveRecord::RecordInvalid) { User.create!(hca_id: "ident!fiona") }
  end
end
