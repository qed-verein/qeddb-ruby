# Wohin es nach dem Login zurückgeht, wenn eine Anwendung per OpenID Connect einen
# Login angefordert hat (config/initializers/doorkeeper*.rb).
#
# Die URL wird nur direkt nach einem Login benutzt. Damit sind prompt=login und
# max_age bereits erfüllt und müssen raus, sonst verlangt der zweite Aufruf gleich
# noch einen Login. Den Zeitpunkt des Logins kann die Anwendung trotzdem prüfen, er
# steht als auth_time im ID-Token.
module OidcReturnUrl
  # Nur mit diesen Werten von prompt geht es nach dem Login weiter.
  RESUMABLE_PROMPTS = %w[login consent create].freeze

  # Die URL landet im Session-Cookie. Wenn dieser enkodiert 4kb übersteigen
  # würde, werfen wir einen 500er. Dann ist kein redirect besser.
  MAX_BYTES = 1500

  # Kann es mit diesem prompt nach einem Login weitergehen?
  def self.resumable?(request)
    (prompts(request) - RESUMABLE_PROMPTS).empty?
  end

  # nil, wenn es nach dem Login nicht zur Anwendung zurückgehen soll oder kann
  def self.for(request)
    return unless resumable?(request)

    prompts = prompts(request) - ['login']
    query = request.query_parameters.except('prompt', 'max_age')
    query['prompt'] = prompts.join(' ') if prompts.any?
    url = query.empty? ? request.path : "#{request.path}?#{query.to_query}"
    url if url.bytesize <= MAX_BYTES
  end

  def self.prompts(request)
    request.query_parameters['prompt'].to_s.split
  end
  private_class_method :prompts
end
