# frozen_string_literal: true

RSpec.describe "config/size.yml" do
  it "flags a method longer than ten lines" do
    body = Array.new(11) { |index| "    step_#{index}" }.join("\n")
    source = "class Refund\n  def call\n#{body}\n  end\nend\n"

    expect(offenses(source)).to eq(["Metrics/MethodLength"])
  end

  it "counts a multi-line hash as one line" do
    pairs = Array.new(12) { |index| "      key_#{index}: #{index}," }.join("\n")
    source = "class Refund\n  def call\n    {\n#{pairs}\n    }\n  end\nend\n"

    expect(offenses(source)).to be_empty
  end

  it "flags a dense method on ABC size" do
    source = <<~RUBY
      class Refund
        def call
          quote = order.quote || store.quotes.find(order.quote_id)
          taken = allocated.fetch(quote.id, []) + Allocator.insured_elsewhere(quote).map(&:id)
          allocation = Allocator.insured_items_for(quote, order.line_items, allocated: taken)
          allocated[quote.id] = allocated.fetch(quote.id, []) + allocation.items.map(&:id)
          data(quote, allocation.items, store.currency) if allocation.items.any?
        end
      end
    RUBY

    expect(offenses(source)).to eq(["Metrics/AbcSize"])
  end

  it "flags a method with too many branches" do
    conditions = Array.new(7) { |index| "    return #{index} if step_#{index}?" }.join("\n")
    source = "class Refund\n  def call\n#{conditions}\n  end\nend\n"

    expect(offenses(source)).to eq(["Metrics/CyclomaticComplexity"])
  end
end
