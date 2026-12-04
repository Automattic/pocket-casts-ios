# frozen_string_literal: true

source 'https://rubygems.org'

gem 'commonmarker'
gem 'danger-dangermattic', git: 'https://github.com/Automattic/dangermattic', branch: 'ainfra-4085-add-a-dangermattic-check-that-flags-secrets-added-in-a-pr-diff'
gem 'fastlane', '~> 2.242'
gem 'fastlane-plugin-firebase_app_distribution', '~> 1.0'
gem 'fastlane-plugin-sentry', '~> 2.8'
gem 'fastlane-plugin-wpmreleasetoolkit', '~> 15.4.1'
# To avoid errors like:
#
# SSL_connect returned=1 errno=0 peeraddr=3.5.132.155:443 state=error: certificate verify failed (unable to get certificate CRL)
#
# See https://github.com/ruby/openssl/issues/949
gem 'openssl', '~> 4.0'
# At some point, the Rake gem end up at version 13.x. At the time of writing,
# the release-toolkit Fastlane pluging requires it to be `~> 12.3`. This repo
# doesn't use Rake directly, so, to ensure the dependencies can resolve, let's
# relax its constraint.
gem 'rake', '>= 12.0', '< 14.0'
gem 'rubocop', '~> 1.92'
gem 'watchbuild'
