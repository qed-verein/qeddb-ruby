class SessionsController < ApplicationController
  skip_before_action :require_login, only: %i[new create destroy]

  # Ein Benutzer ruft das Loginformular auf
  def new
    redirect_to root_url, notice: t('.already') if logged_in?
    @person = Person.new
  end

  # Der Benutzer hat das ausgefüllte Loginformular abgeschickt
  def create
    # Z.B. wenn das Loginformular in zwei Tabs offen war
    return redirect_to root_url, notice: t('sessions.new.already') if logged_in?

    @person = login(params[:account_name], params[:password])
    if @person
      session[:auth_time] = Time.current.to_i
      redirect_to_before_login_path root_path, notice: t('.success')
    else
      flash.now[:error] = t('.failed')
      render 'new'
    end
  end

  # Der Benutzer hat auf Logout geklickt
  def destroy
    logout
    redirect_to login_url, notice: t('.complete')
  end
end
