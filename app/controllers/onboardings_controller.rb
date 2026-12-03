# Mr. P's tour (shared/_onboarding): marks it done, finished or skipped, so it
# never shows again. Only ever sets the time once.
class OnboardingsController < DashboardController
  def update
    current_user.update!(onboarding_finished_at: Time.current) unless current_user.onboarding_finished?
    head :no_content
  end
end
