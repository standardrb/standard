require "rubocop"

module Standard
  module Runners
    class Rubocop
      def call(config)
        options = config.rubocop_options.dup
        # RuboCop shares this hash with the formatters and uses its entries for caching.
        options.instance_variable_set(:@standard_todo_warning_state, {printed: false})
        rubocop_runner = RuboCop::CLI::Command::ExecuteRunner.new(
          RuboCop::CLI::Environment.new(
            without_parallelizing_in_stdin_mode(options),
            config.rubocop_config_store,
            config.paths
          )
        )

        rubocop_runner.run
      end

      private

      # This is a workaround for an issue with how `parallel` and `stdin`
      # interact when invoked in this way. See:
      #   https://github.com/standardrb/standard/issues/536
      def without_parallelizing_in_stdin_mode(options)
        if options[:stdin]
          options.delete(:parallel)
        end

        options
      end
    end
  end
end
