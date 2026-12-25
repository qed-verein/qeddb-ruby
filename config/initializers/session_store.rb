# Das Session-Cookie der QEDDB ist zugleich das Single-Sign-On-Cookie für alle
# Anwendungen, die sich per OpenID Connect über die QEDDB einloggen.
#
# Alle Subdomains von qed-verein.de gelten für Browser als "same site". Eine
# kompromittierte Anwendung auf einer anderen Subdomain könnte daher Cookies für
# .qed-verein.de setzen und der QEDDB unterschieben (Session Fixation). Mit dem
# Präfix __Host- akzeptiert der Browser das Cookie nur, wenn es von genau diesem
# Host über HTTPS ohne Domain-Attribut gesetzt wurde.
#
# Das Präfix erfordert HTTPS, daher nur in Produktion.
Rails.application.config.session_store :cookie_store,
                                       key: Rails.env.production? ? '__Host-qeddb_session' : '_qeddb_ruby_session',
                                       secure: Rails.env.production?,
                                       same_site: :lax
