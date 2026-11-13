ENV["RAILS_ENV"] ||= "test"

# Coverage is opt-in (it slows the run): COVERAGE=1 bin/rails test → coverage/index.html.
# It must start before the app is loaded.
if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start "rails" do
    enable_coverage :branch
  end
end

require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Each parallel worker reports its own coverage; SimpleCov merges them.
    if ENV["COVERAGE"]
      parallelize_setup { |worker| SimpleCov.command_name "#{SimpleCov.command_name}-#{worker}" }
      parallelize_teardown { SimpleCov.result }
    end

    # No fixtures: tests create the records they need inline. Only
    # test/fixtures/files (uploads for file_fixture) exists.

    # Add more helper methods to be used by all tests here...
  end
end
