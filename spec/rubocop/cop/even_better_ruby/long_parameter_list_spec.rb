# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::LongParameterList do
  it "flags a method with more than three positional parameters" do
    source = <<~RUBY
      class Refund
        def charge(shipment, amount, currency, reason = nil)
        end
      end
    RUBY

    expect(offenses(source)).to eq(["EvenBetterRuby/LongParameterList"])
  end

  it "flags an initialize with more than three positional parameters" do
    source = <<~RUBY
      class Refund
        def initialize(shipment, amount, currency, reason)
        end
      end
    RUBY

    expect(offenses(source)).to eq(["EvenBetterRuby/LongParameterList"])
  end

  it "accepts keyword parameters" do
    source = <<~RUBY
      class Refund
        def charge(shipment, amount:, currency:, reason: nil, **options, &block)
        end
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "flags a job taking more than four arguments" do
    source = <<~RUBY
      class CartInsuranceCancelledWorker
        include Sidekiq::Job

        def perform(shipment_id, variant, order_number, buyer_amount, buyer_currency)
        end
      end
    RUBY

    expect(offenses(source)).to eq(["EvenBetterRuby/LongParameterList"])
  end

  it "flags a perform under app/jobs taking more than four arguments" do
    source = <<~RUBY
      class CartInsuranceCancelledWorker
        def perform(shipment_id, variant, order_number, buyer_amount, buyer_currency)
        end
      end
    RUBY

    expect(offenses(source, path: "app/jobs/cart_insurance_cancelled_worker.rb")).to eq(["EvenBetterRuby/LongParameterList"])
  end

  it "accepts a job taking four arguments" do
    source = <<~RUBY
      class CartInsuranceCancelledJob < ApplicationJob
        def perform(shipment_id, variant, order_number, cancelled_on)
        end
      end
    RUBY

    expect(offenses(source)).to be_empty
  end
end
