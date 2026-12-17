#*********************************************************************
#   Copyright 2019 Regents of the University of California
#   All rights reserved
#*********************************************************************
# See https://itnext.io/docker-rails-puma-nginx-postgres-999cd8866b18

FROM public.ecr.aws/docker/library/ruby:3.4 as build
ARG BUILD_TAG
RUN apt-get update -y -qq && \
  apt-get install -y build-essential libpq-dev nodejs && \
  apt-get -y upgrade

# Set an environment variable where the Rails app is installed to inside of Docker image
ENV RAILS_ROOT /var/www/app_name
RUN mkdir -p $RAILS_ROOT $RAILS_ROOT/log

# Set working directory
WORKDIR $RAILS_ROOT

# Setting env up
ENV RAILS_ENV='docker'
ENV RACK_ENV='docker'
ENV RAILS_MAX_THREADS=5

# Adding gems
COPY Gemfile Gemfile
COPY Gemfile.lock Gemfile.lock

RUN gem install bundler
RUN bundle install 
RUN mkdir pid

# Adding project files
COPY . .
RUN bundle install 

# Build a discardable master.key and credentials.yml.enc file for docker deployment
RUN EDITOR=nano bundle exec rails credentials:edit

RUN SSM_SKIP_RESOLUTION=Y bundle exec rails assets:precompile && \
    bundle exec rails dev:cache
    
RUN if [ -n "$BUILD_TAG" ]; then \
      echo "${BUILD_TAG}." > .version; \
    else \
      echo "Docker Build $(date)" > .version; \
    fi

FROM public.ecr.aws/docker/library/ruby:3.4

RUN apt-get update -y -qq && \
  apt-get -y upgrade

# Set an environment variable where the Rails app is installed to inside of Docker image
ENV RAILS_ROOT /var/www/app_name
RUN mkdir -p $RAILS_ROOT $RAILS_ROOT/log
RUN mkdir pid

# Set working directory
WORKDIR $RAILS_ROOT

# Setting env up
ENV RAILS_ENV='docker'
ENV RACK_ENV='docker'
ENV RAILS_MAX_THREADS=5

COPY --from=build --exclude=tmp/ $RAILS_ROOT $RAILS_ROOT
COPY --from=build /usr/local/bundle /usr/local/bundle

EXPOSE 3000 8086 1234

# https://serverfault.com/questions/683605/docker-container-time-timezone-will-not-reflect-changes
ENV TZ=America/Los_Angeles
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

CMD ["sh", "-c", "bundle exec puma -C config/application.rb -p 8086 -t 0:$RAILS_MAX_THREADS"]
