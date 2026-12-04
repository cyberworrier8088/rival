# Direct uploads let a browser send a file straight to storage. Rival doesn't
# use them (files go through the forms), but Active Storage mounts the
# endpoint for everyone, signed in or not, so anyone could fill the disk.
# Only the signed-in may use it.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.before_action do
    head :unauthorized unless session[:user_id] && User.exists?(session[:user_id])
  end
end
