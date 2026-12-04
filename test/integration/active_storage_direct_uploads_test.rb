require "test_helper"

class ActiveStorageDirectUploadsTest < ActionDispatch::IntegrationTest
  BLOB = { blob: { filename: "a.png", byte_size: 10, checksum: "x", content_type: "image/png" } }.freeze

  test "direct uploads need sign in, so strangers can't fill the disk" do
    assert_no_difference "ActiveStorage::Blob.count" do
      post rails_direct_uploads_path, params: BLOB, as: :json
    end
    assert_response :unauthorized
  end

  test "signed in people can still use them" do
    sign_in_as sub: users(:fiona).hca_id
    assert_difference "ActiveStorage::Blob.count", 1 do
      post rails_direct_uploads_path, params: BLOB, as: :json
    end
    assert_response :success
  end
end
