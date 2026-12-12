require_relative "test_helper"
require "open3"
require "tempfile"
require "tmpdir"

class StandardrbTest < UnitTest
  FIXTURE_ROOT_FOLDER = "test/fixture"
  TEST_ROOT_FOLDER = "tmp/tests/standardrb"

  # Initialize the test folder once for all the tests
  # in this file.
  FileUtils.rm_rf(TEST_ROOT_FOLDER)
  FileUtils.mkdir_p(TEST_ROOT_FOLDER)

  def test_project_a_failure_output
    stdout, _, status = run_standardrb("test/fixture/project/a")

    refute status.success?
    assert_same_lines <<~MSG, stdout
      #{standard_greeting}
        lib/foo/do_lint.rb:1:1: Lint/UselessAssignment: Useless assignment to variable - `useless_assignment`.
        lib/foo/meh/do_lint.rb:1:1: Lint/UselessAssignment: Useless assignment to variable - `useless_assignment`.
        lib/do_lint.rb:1:1: Lint/UselessAssignment: Useless assignment to variable - `useless_assignment`.
      standard: Run `standardrb --fix` to fix up to 3 problems.
    MSG
  end

  def test_generate_todo
    assert_generate_todo("standardrb/generate_todo", "generate_todo", %w[--generate-todo --config ./.standard.yml])
  end

  def test_generate_todo_existing
    assert_generate_todo("standardrb/generate_todo_existing", "generate_todo_existing", %w[--generate-todo --config ./.standard.yml])
  end

  def test_migration_warning_goes_to_stderr
    project = "test/fixture/standardrb/generate_todo_existing"
    todo_path = File.expand_path(".standard_todo.yml", project)
    stdout, stderr, status = run_standardrb(project)

    assert_equal 1, status.exitstatus
    assert_includes stderr, <<~MSG
      WARNING: this project is being migrated to standard gradually via `#{todo_path}` and is ignoring these files:
        useless_assignment.rb
    MSG
    assert_equal <<~MSG, stdout
      #{standard_greeting}
        assignment_in_condition.rb:3:12: Lint/AssignmentInCondition: Wrap assignment in parentheses if intentional
    MSG
  end

  def test_migration_warning_prints_once_with_multiple_standard_formatters
    project = "test/fixture/standardrb/generate_todo_existing"
    todo_path = File.expand_path(".standard_todo.yml", project)
    expected_report = <<~MSG
      #{standard_greeting}
        assignment_in_condition.rb:3:12: Lint/AssignmentInCondition: Wrap assignment in parentheses if intentional
    MSG

    Tempfile.create("standardrb-report") do |report|
      stdout, stderr, status = run_standardrb(project, [
        "--format", "Standard::Formatter", "--format", "Standard::Formatter", "--out", report.path
      ])

      assert_equal 1, status.exitstatus
      assert_equal expected_report, stdout
      assert_equal expected_report, File.read(report.path)
      assert_equal 1, stderr.scan(/^WARNING: this project is being migrated/).size
      assert_includes stderr, <<~MSG
        WARNING: this project is being migrated to standard gradually via `#{todo_path}` and is ignoring these files:
          useless_assignment.rb
      MSG
    end
  end

  def test_switching_from_json_to_standard_reuses_the_cache
    project = "test/fixture/standardrb/generate_todo_existing"

    Dir.mktmpdir("standardrb-cache") do |cache_dir|
      args = ["--debug", "--cache", "true", "--cache-root", cache_dir, "assignment_in_condition.rb"]
      json_output, _, json_status = run_standardrb(project, args + %w[--format json])
      stdout, _, status = run_standardrb(project, args)

      assert_equal 1, json_status.exitstatus
      refute_includes json_output, "Loading cache from"
      assert_equal 1, status.exitstatus
      assert_includes stdout, "Loading cache from"
    end
  end

  def test_project_a_forwards_rubocop_options
    stdout, _, status = run_standardrb("test/fixture/project/a", %w[--only Style/TrivialAccessors])

    assert status.success?
    assert_equal "", stdout
  end

  def test_project_with_cwd_in_nested_path
    stdout, _, status = run_standardrb("test/fixture/project/a/lib/foo")

    refute status.success?
    assert_same_lines <<~MSG, stdout
      #{standard_greeting}
        do_lint.rb:1:1: Lint/UselessAssignment: Useless assignment to variable - `useless_assignment`.
        meh/do_lint.rb:1:1: Lint/UselessAssignment: Useless assignment to variable - `useless_assignment`.
      standard: Run `standardrb --fix` to fix up to 2 problems.
    MSG
  end

  def test_quoted_symbols_are_enforced
    stdout, _, status = run_standardrb("test/fixture/quoted_symbols")
    refute status.success?, stdout
    assert_equal stdout.scan(/.*\.rb.*/), [
      "  test.rb:2:5: Style/QuotedSymbols: Prefer double-quoted symbols unless you need single quotes to avoid extra backslashes for escaping."
    ]
  end

  def test_extend_config_option
    stdout, _, status = run_standardrb("test/fixture/extend_config/project")

    refute status.success?
    assert_same_lines <<~MSG, stdout
      #{standard_greeting}
        oranges.rb:1:1: Bananas/BananasOnly: Bananas only! No oranges.
    MSG
  end

  def test_plugins_options
    stdout, _, status = run_standardrb("test/fixture/plugins/project")

    refute status.success?
    assert_same_lines <<~MSG, stdout
      #{standard_greeting}
      standard: Run `standardrb --fix` to potentially fix one problem.
        olives.rb:1:10: Style/StringLiterals: Prefer double-quoted strings unless you need single quotes to avoid extra backslashes for escaping.
        olives.rb:1:1: Bananas/BananasOnly: Bananas only! No steak or apples or shenanigans.
    MSG
  end

  private

  def run_standardrb(cwd, args = [])
    Open3.capture3(File.join(__dir__, "../exe/standardrb"), *args, chdir: cwd)
  end

  def assert_same_lines(expected, actual)
    assert_equal expected.split("\n").sort, actual.split("\n").sort
  end

  def assert_generate_todo(fixture_subfolder, test_subfolder, arguments)
    fixture_folder = File.join(FIXTURE_ROOT_FOLDER, fixture_subfolder)
    test_folder = File.join(TEST_ROOT_FOLDER, test_subfolder)

    FileUtils.cp_r(File.join(fixture_folder, "."), test_folder)

    stdout, _, status = run_standardrb(test_folder, arguments)

    # The generate todo returns the Rubocop result which is non-zero
    # if any linting errors where found.
    refute status.success?
    assert stdout.empty?

    assert File.exist?(File.join(test_folder, ".standard_todo.yml"))
    assert_equal File.read(File.join(test_folder, ".standard_todo_expected.yml")), File.read(File.join(test_folder, ".standard_todo.yml"))
  end
end
