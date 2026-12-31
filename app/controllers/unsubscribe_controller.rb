# Dieser Controller ist gedacht für E-Mailheader der Form
# List-Unsubscribe: https://qeddb.qed-verein.de/unsubscribe/{token}
# List-Unsubscribe-Post: List-Unsubscribe=One-Click
class UnsubscribeController < ApplicationController
  skip_before_action :require_login
  # CSRF-Violation ist hier working as intended, weil wir ja direkte POSTs annehmen wollen
  skip_forgery_protection only: :create

  before_action :load_token

  # Handler für GET: Kein unsubscribe, weil Mailprogramme tlw. Links scannen und das dann ein unsubscribe auslösen würde
  def show; end

  # Handler für POST: Hier direktes unsubscribe für one-click-Funktionalität
  def create
    @token.unsubscribe!
    render :done
  end

  private

  def load_token
    @token = UnsubscribeToken.includes(:mailinglist)
                             .find_by(token_digest: UnsubscribeToken.digest(params[:token]))
    if @token.nil? || @token.expired?
      render :invalid, status: :not_found
    elsif !@token.mailinglist.can_unsubscribe
      render :not_allowed, status: :forbidden
    end
  end
end
