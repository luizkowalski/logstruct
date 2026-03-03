# typed: true
# frozen_string_literal: true

require "test_helper"

module LogStruct
  module Integrations
    class LogrageIgnoreTest < ActiveSupport::TestCase
      def setup
        @saved_ignore_tests = ::Lograge.ignore_tests.dup
        ::Lograge.ignore_nothing
      end

      def teardown
        ::Lograge.ignore_nothing
        @saved_ignore_tests.each { |t| ::Lograge.ignore(t) }
      end

      # When config.silence_healthcheck_path = "/up" is set in Rails,
      # LogStruct should register a Lograge ignore test so requests to that
      # path are not logged (Lograge subscribes to process_action notifications,
      # which Rails::Rack::SilenceRequest middleware does NOT suppress).
      def test_silence_healthcheck_path_is_registered_as_lograge_ignore
        with_silence_path("/up") do
          LogStruct::Integrations::Lograge.register_ignore_tests

          event = build_event(path: "/up", controller: "Rails::HealthController", action: "show")

          assert ::Lograge.ignore?(event),
            "Expected /up to be ignored when silence_healthcheck_path is '/up'"
        end
      end

      def test_non_silenced_paths_are_not_ignored
        with_silence_path("/up") do
          LogStruct::Integrations::Lograge.register_ignore_tests

          event = build_event(path: "/api/users", controller: "UsersController", action: "index")

          refute ::Lograge.ignore?(event),
            "Expected /api/users to NOT be ignored when only /up is silenced"
        end
      end

      def test_no_ignore_registered_when_silence_path_is_nil
        with_silence_path(nil) do
          LogStruct::Integrations::Lograge.register_ignore_tests

          event = build_event(path: "/up", controller: "Rails::HealthController", action: "show")

          refute ::Lograge.ignore?(event),
            "Expected /up to NOT be ignored when silence_healthcheck_path is nil"
        end
      end

      def test_no_ignore_registered_when_silence_path_is_empty_string
        with_silence_path("") do
          LogStruct::Integrations::Lograge.register_ignore_tests

          event = build_event(path: "/up", controller: "Rails::HealthController", action: "show")

          refute ::Lograge.ignore?(event),
            "Expected no ignore registered when silence_healthcheck_path is empty"
        end
      end

      def test_ignore_actions_via_lograge_config_still_works
        ::Lograge.ignore_actions(["Rails::HealthController#show"])

        event = build_event(path: "/up", controller: "Rails::HealthController", action: "show")

        assert ::Lograge.ignore?(event),
          "Expected Rails::HealthController#show to be ignored via lograge ignore_actions"
      end

      def test_ignore_actions_does_not_affect_other_actions
        ::Lograge.ignore_actions(["Rails::HealthController#show"])

        event = build_event(path: "/logging/basic", controller: "LoggingController", action: "test_basic")

        refute ::Lograge.ignore?(event),
          "Expected LoggingController#test_basic to NOT be ignored"
      end

      private

      def build_event(path:, controller:, action:)
        ActiveSupport::Notifications::Event.new(
          "process_action.action_controller",
          Time.now.to_f,
          Time.now.to_f + 0.01,
          "event-id",
          {path: path, controller: controller, action: action, status: 200}
        )
      end

      def with_silence_path(path)
        config = Rails.application.config
        original = config.respond_to?(:silence_healthcheck_path) ? config.silence_healthcheck_path : nil
        config.silence_healthcheck_path = path
        yield
      ensure
        config.silence_healthcheck_path = original
      end
    end
  end
end
