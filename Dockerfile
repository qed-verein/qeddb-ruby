# Dev image für compose, unser code wird bind-mounted damit wir keinen
# re-build für Änderungen brauchen. Die dependencies werden ins Bild
# gebacken -> Änderungen an diesen brauchen einen re-build

# Der ruby-container braucht die node_modules von hier, aber nicht node
# selbst -> build container als Quelle dafür und image für den
# yarn container
# Wenn das mal auf 25 hoch geht müssen wir wahrscheinlich corepack manuell
# installieren.
FROM node:24-slim AS yarn
# Corepack nimmt die yarn-Version aus "packageManager" in package.json
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_HOME=/corepack
# Cypress hat einen eigenen container, also brauchen wir hier nicht den großen
# browser download
ENV CYPRESS_INSTALL_BINARY=0
ENV YARN_CACHE_FOLDER=/yarn-cache
RUN corepack enable
WORKDIR /app
COPY package.json yarn.lock ./
RUN --mount=type=cache,target=/yarn-cache \
    yarn install --frozen-lockfile

# Rails
FROM ruby:4.0.10
WORKDIR /app
# Persistiere Gem-Cache, dann sind kleinere Änderungen schneller
ENV BUNDLE_GLOBAL_GEM_CACHE=true BUNDLE_USER_CACHE=/bundle-cache
COPY Gemfile Gemfile.lock ./
RUN --mount=type=cache,target=/bundle-cache \
    bundle install --jobs "$(nproc)"
# sprockets nimmt relevanten Teil der node_modules und serviert den.
# Außerhalb von /app, da dort das Projekt gemountet wird (s. config/initializers/assets.rb)
COPY --from=yarn /app/node_modules /node_modules
ENV NODE_MODULES_PATH=/node_modules
