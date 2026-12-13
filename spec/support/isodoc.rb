# Loads the helpers scoped to the restored isodoc specs. spec_helper keeps
# its own contracts and globs spec/support/**, so the isodoc helpers live in
# spec/isodoc/support/helpers.rb and are pulled in from here.
require_relative "../isodoc/support/helpers"

RSpec.configure do |config|
  # The gem_tasks examples invoke rake build against the repo working tree
  # (compiling lib SCSS, staging artifacts). They run only under an opt-in
  # env, never on a plain `rake` or CI pass.
  config.filter_run_excluding mutates_repo: true unless ENV["RSPEC_MUTATES_REPO"]
end
