module PolicyHelper
  def privileged_and_active?(user, mode)
    mode == 'privileged' && user.present? && user.active_for_authentication?
  end

  # ist user ein Admin und im privilegierten Modus?
  def active_admin?(user, mode)
    privileged_and_active?(user, mode) && user.admin?
  end

  # ist user ein board_member und im privilegierten Modus?
  def active_board_member?(user, mode)
    privileged_and_active?(user, mode) && user.board_member?
  end

  # ist user ein Treasurer und im privilegierten Modus?
  def active_treasurer?(user, mode)
    privileged_and_active?(user, mode) && user.treasurer?
  end

  # ist user ein Auditor und im privilegierten Modus?
  def active_auditor?(user, mode)
    privileged_and_active?(user, mode) && user.auditor?
  end
end
