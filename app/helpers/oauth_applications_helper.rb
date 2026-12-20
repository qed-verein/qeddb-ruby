module OauthApplicationsHelper
  # Menüeintrag zur Verwaltung der Anwendungen, die sich über die QEDDB einloggen
  def oauth_applications_link
    return unless policy(OauthApplication).index?

    link_to OauthApplication.model_name.human(count: :other), oauth_applications_path
  end
end
