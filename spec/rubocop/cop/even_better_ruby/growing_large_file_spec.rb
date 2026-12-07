# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::GrowingLargeFile do
  it "flags a class longer than the limit" do
    methods = Array.new(70) { |index| "  def step_#{index}\n    #{index}\n  end\n" }.join
    source = "class BuildShipmentsService\n#{methods}end\n"

    expect(offenses(source, path: "app/services/build_shipments_service.rb")).to eq(["EvenBetterRuby/GrowingLargeFile"])
  end

  it "flags a module longer than the limit" do
    methods = Array.new(70) { |index| "  def step_#{index}\n    #{index}\n  end\n" }.join
    source = "module ShipmentSteps\n#{methods}end\n"

    expect(offenses(source, path: "app/models/shipment_steps.rb")).to eq(["EvenBetterRuby/GrowingLargeFile"])
  end

  it "accepts a class within the limit" do
    methods = Array.new(60) { |index| "  def step_#{index}\n    #{index}\n  end\n" }.join
    source = "class BuildShipmentsService\n#{methods}end\n"

    expect(offenses(source, path: "app/services/build_shipments_service.rb")).to be_empty
  end
end
