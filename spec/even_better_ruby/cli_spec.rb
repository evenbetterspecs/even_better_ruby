# frozen_string_literal: true

RSpec.describe EvenBetterRuby::CLI do
  # Runs the CLI inside a fresh git repo and returns [exit status, ["path:line cop"], stderr].
  # `committed` is the first commit, `committed_later` a second one, `changed` is left uncommitted.
  def run_in_repo(args, committed:, committed_later: {}, changed: {})
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        RuboCop::PathUtil.reset_pwd # RuboCop memoizes the cwd
        write = ->(files) { files.each { |path, source| FileUtils.mkdir_p(File.dirname(path)) && File.write(path, source) } }
        system("git init -q && git config user.email t@t && git config user.name t", exception: true)
        write[committed]
        system("git add -A && git commit -qm init", exception: true)
        write[committed_later]
        system("git add -A && git commit -qm later", exception: true) if committed_later.any?
        write[changed]

        stdout, stderr = $stdout, $stderr
        $stdout, $stderr = StringIO.new, StringIO.new
        status = described_class.run([*args, "--format", "json"])
        out, err = $stdout.string, $stderr.string
        $stdout, $stderr = stdout, stderr

        found = out.empty? ? [] : JSON.parse(out).fetch("files").flat_map do |file|
          file["offenses"].map { |o| "#{file["path"]}:#{o["location"]["line"]} #{o["cop_name"]}" }
        end
        [status, found, err]
      end
    end
  ensure
    RuboCop::PathUtil.reset_pwd # back to the gem's directory, whose Ruby version the other specs parse with
  end

  describe ".run" do
    it "reports only offenses on lines changed since HEAD" do
      before_change = <<~RUBY
        class Refund
          def charge(a, b, c, d)
          end
        end
      RUBY
      after_change = <<~RUBY
        class Refund
          def charge(a, b, c, d)
          end

          def void(a, b, c, d)
          end
        end
      RUBY

      status, found, = run_in_repo([], committed: { "refund.rb" => before_change }, changed: { "refund.rb" => after_change })

      expect(found).to eq(["refund.rb:5 EvenBetterRuby/LongParameterList"])
      expect(status).to eq(1)
    end

    it "reports the lines changed since the given base" do
      source = "class Refund\n  def charge(a, b, c, d)\n  end\nend\n"

      _, found, = run_in_repo(["--diff=HEAD~1"], committed: { "README" => "x" }, committed_later: { "refund.rb" => source })

      expect(found).to eq(["refund.rb:2 EvenBetterRuby/LongParameterList"])
    end

    it "reports every offense with --all" do
      source = "class Refund\n  def charge(a, b, c, d)\n  end\nend\n"

      _, found, = run_in_repo(["--all", "--cache", "false"], committed: { "refund.rb" => source })

      expect(found).to eq(["refund.rb:2 EvenBetterRuby/LongParameterList"])
    end

    it "reports every offense of an untracked file and skips files the config excludes" do
      source = "class Refund\n  def charge(a, b, c, d)\n  end\nend\n"

      _, found, = run_in_repo(["--diff"], committed: { "README" => "x" },
                                          changed: { "refund.rb" => source, "spec/refund_spec.rb" => source })

      expect(found).to eq(["refund.rb:2 EvenBetterRuby/LongParameterList"])
    end

    it "reports a long method when a line inside it changed" do
      body = Array.new(10) { |index| "    step_#{index}" }
      before_change = "class Refund\n  def call\n#{body.join("\n")}\n  end\nend\n"
      after_change = "class Refund\n  def call\n#{body.insert(5, "    step_new").join("\n")}\n  end\nend\n"

      _, found, = run_in_repo([], committed: { "refund.rb" => before_change }, changed: { "refund.rb" => after_change })

      expect(found).to eq(["refund.rb:2 Metrics/MethodLength"])
    end

    it "skips a long method that did not change" do
      body = Array.new(11) { |index| "    step_#{index}" }.join("\n")
      before_change = "class Refund\n  def call\n#{body}\n  end\nend\n"
      after_change = "class Refund\n  def call\n#{body}\n  end\n\n  def void\n  end\nend\n"

      _, found, = run_in_repo([], committed: { "refund.rb" => before_change }, changed: { "refund.rb" => after_change })

      expect(found).to be_empty
    end

    context "when nothing changed" do
      it "exits successfully without inspecting" do
        status, found, err = run_in_repo(["--diff"], committed: { "refund.rb" => "x = 1\n" })

        expect([status, found, err]).to eq([0, [], "No changes since HEAD.\n"])
      end
    end

    context "when asked for the version" do
      it "prints the gem's version and RuboCop's" do
        output = StringIO.new
        stdout, $stdout = $stdout, output

        status = described_class.run(["--version"])

        $stdout = stdout
        expect(output.string).to eq("even_better_ruby #{EvenBetterRuby::VERSION} (RuboCop #{RuboCop::Version::STRING})\n")
        expect(status).to eq(0)
      end
    end

    context "when combined with autocorrect" do
      it "refuses to run" do
        status, _, err = run_in_repo(["--diff", "-a"], committed: { "README" => "x" }, changed: { "README" => "y" })

        expect(status).to eq(2)
        expect(err).to eq("Autocorrect would rewrite lines outside the diff: run it with --all.\n")
      end
    end

    context "when a snake_case string is added in several files" do
      it "reports it in each file" do
        job = "class CancelledWorker\n  def perform(variant)\n    return unless variant == \"shopify_order_cancelled\"\n  end\nend\n"
        mailer = "class CancelledMailer\n  def deliver\n    CancelledWorker.perform_async(\"shopify_order_cancelled\")\n  end\nend\n"

        _, found, = run_in_repo([], committed: { "README" => "x" },
                                    changed: { "cancelled_worker.rb" => job, "cancelled_mailer.rb" => mailer })

        expect(found).to contain_exactly(
          "cancelled_worker.rb:3 EvenBetterRuby/DuplicateDomainLiteral",
          "cancelled_mailer.rb:3 EvenBetterRuby/DuplicateDomainLiteral"
        )
      end

      it "skips keys and constant values" do
        job = "class CancelledWorker\n  VARIANT = \"shopify_order_cancelled\"\n  def perform\n    { \"cancelled_no_charge\" => metadata[\"void_pending_id\"] }\n  end\nend\n"
        mailer = "class CancelledMailer\n  def deliver\n    [t(\"cancelled_no_charge\"), \"shopify_order_cancelled\".size, ENV.fetch(\"void_pending_id\")]\n  end\nend\n"

        _, found, = run_in_repo([], committed: { "README" => "x" },
                                    changed: { "cancelled_worker.rb" => job, "cancelled_mailer.rb" => mailer })

        expect(found).to eq(["cancelled_mailer.rb:3 EvenBetterRuby/DuplicateDomainLiteral"])
      end

      it "skips a string added in a single file" do
        job = "class CancelledWorker\n  def perform(variant)\n    variant == \"shopify_order_cancelled\" || variant == \"shopify_order_cancelled\"\n  end\nend\n"

        _, found, = run_in_repo([], committed: { "README" => "x" }, changed: { "cancelled_worker.rb" => job })

        expect(found).to be_empty
      end
    end

    context "when a new file has no spec" do
      it "reports it on its first line" do
        status, found, err = run_in_repo([], committed: { "README" => "x" }, changed: { "app/services/refund.rb" => "class Refund\nend\n" })

        expect(found).to eq(["app/services/refund.rb:1 EvenBetterRuby/MissingSpec"])
        expect(status).to eq(1)
        expect(err).to be_empty
      end

      it "reports a file committed since the base" do
        _, found, = run_in_repo(["--diff=HEAD~1"], committed: { "README" => "x" }, committed_later: { "lib/refund.rb" => "class Refund\nend\n" })

        expect(found).to eq(["lib/refund.rb:1 EvenBetterRuby/MissingSpec"])
      end

      it "accepts a request spec for a new controller" do
        changed = {
          "app/controllers/refunds_controller.rb" => "class RefundsController\nend\n",
          "spec/requests/refunds_spec.rb" => "describe RefundsController do\nend\n"
        }

        _, found, = run_in_repo([], committed: { "README" => "x" }, changed: changed)

        expect(found).to be_empty
      end

      it "skips a file whose methods are all private" do
        concern = "module Showable\n  private\n\n  def render_it\n  end\n\n  protected def load_it\n  end\nend\n"

        _, found, = run_in_repo([], committed: { "README" => "x" }, changed: { "app/controllers/concerns/showable.rb" => concern })

        expect(found).to be_empty
      end

      it "reports a file with a public method among private ones" do
        concern = "module Showable\n  def show\n  end\n\n  private\n\n  def render_it\n  end\nend\n"

        _, found, = run_in_repo([], committed: { "README" => "x" }, changed: { "app/controllers/concerns/showable.rb" => concern })

        expect(found).to eq(["app/controllers/concerns/showable.rb:1 EvenBetterRuby/MissingSpec"])
      end

      it "skips a changed file that already existed" do
        _, found, = run_in_repo([], committed: { "app/services/refund.rb" => "class Refund\nend\n" },
                                    changed: { "app/services/refund.rb" => "class Refund\n  def call\n  end\nend\n" })

        expect(found).to be_empty
      end

      it "skips it with --all" do
        _, found, = run_in_repo(["--all", "--cache", "false"], committed: { "app/services/refund.rb" => "class Refund\nend\n" })

        expect(found).to be_empty
      end
    end
  end
end
