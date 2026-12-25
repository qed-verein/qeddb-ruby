# Wohin es nach dem Login zurückgeht, wenn eine Anwendung per OpenID Connect einen
# Login angefordert hat (config/initializers/doorkeeper*.rb).
#
# Die URL wird nur direkt nach einem Login benutzt. Damit sind prompt=login und
# max_age bereits erfüllt und müssen raus, sonst verlangt der zweite Aufruf gleich
# noch einen Login. Den Zeitpunkt des Logins kann die Anwendung trotzdem prüfen, er
# steht als auth_time im ID-Token.
module OidcReturnUrl
  # nil bei prompt=none: Die Anwendung will nur wissen, ob jemand eingeloggt ist. Ein
  # späterer Login in der QEDDB hat damit nichts zu tun.
  def self.for(request)
    prompts = request.query_parameters['prompt'].to_s.split
    return if prompts.include?('none')

    prompts.delete('login')
    query = request.query_parameters.except('prompt', 'max_age')
    query['prompt'] = prompts.join(' ') if prompts.any?
    query.empty? ? request.path : "#{request.path}?#{query.to_query}"
  end
end
