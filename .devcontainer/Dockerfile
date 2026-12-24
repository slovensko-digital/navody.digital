# Start with base devcontainer image and install ruby and rails into it
FROM mcr.microsoft.com/devcontainers/base:bookworm

# Build tools, Ruby build dependencies, Node.js 24 and yarn
RUN apt-get update -qq && apt-get install -qq --no-install-recommends \
    build-essential \
    ca-certificates \
    curl \
    gnupg \
    libffi-dev \
    libpq-dev \
    libssl-dev \
    libyaml-dev \
    zlib1g-dev \
  && curl -fsSL https://deb.nodesource.com/setup_24.x | bash - \
  && apt-get install -qq --no-install-recommends nodejs \
  && npm install -g yarn@1

# Install PostgreSQL 14 (same major version as CI)
RUN install -d /usr/share/postgresql-common/pgdg \
  && curl -fsSL -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc https://www.postgresql.org/media/keys/ACCC4CF8.asc \
  && echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] https://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list \
  && apt-get update -qq \
  && apt-get install -qq postgresql-14 postgresql-client-14

# Install chromium-driver
RUN apt-get install -qq chromium-driver

# Install ruby (compiling takes some time)
RUN curl -sSL https://rvm.io/mpapis.asc | gpg --import -
RUN curl -sSL https://rvm.io/pkuczynski.asc | gpg --import -
RUN curl -sSL https://get.rvm.io | bash -s
RUN /bin/bash -l -c ". /etc/profile.d/rvm.sh && rvm install 4.0.10"

# Install Rails
RUN /bin/bash -l -c ". /etc/profile.d/rvm.sh && gem install rails"
RUN chown -R vscode /usr/local/rvm

# Default value to allow debug server to serve content over GitHub Codespace's port forwarding service
# The value is a comma-separated list of allowed domains
ENV RAILS_DEVELOPMENT_HOSTS=".githubpreview.dev"
