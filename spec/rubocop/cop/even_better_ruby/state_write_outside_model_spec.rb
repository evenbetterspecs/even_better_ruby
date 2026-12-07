# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::StateWriteOutsideModel do
  it "flags a state written to a literal on another object" do
    source = <<~RUBY
      class RefundJob < ApplicationJob
        def perform(fulfillment, job)
          fulfillment.update!(state: "refund_pending")
          fulfillment.update!(state: "refund_failed", last_error: job["error_message"]) if fulfillment.state == "refund_pending"
        end
      end
    RUBY

    expect(offenses(source, path: "app/jobs/refund_job.rb")).to eq(
      ["EvenBetterRuby/StateWriteOutsideModel", "EvenBetterRuby/StateWriteOutsideModel", "EvenBetterRuby/PredicateOverLiteralComparison"]
    )
  end

  it "suggests the enum bang method for a single state write" do
    source = <<~RUBY
      class RefundJob < ApplicationJob
        def perform(fulfillment)
          fulfillment.update!(state: "refund_pending")
        end
      end
    RUBY

    expect(offenses(source, path: "app/jobs/refund_job.rb", field: "message")).to contain_exactly(a_string_including("`fulfillment.refund_pending!`"))
  end

  it "flags several attributes written with a state" do
    source = <<~RUBY
      class ReopenRefunds
        def call(scope)
          scope.find_each { |fulfillment| fulfillment.update!(state: "refund_pending", cancellation_source: ORDER_CANCELLED_SOURCE, last_error: nil) }
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/reopen_refunds.rb", field: "message")).to contain_exactly(
      a_string_including("a method named after why it changes")
    )
  end

  it "flags state attributes by suffix, constants and the other update methods" do
    source = <<~RUBY
      class ShipmentSync
        def call(shipment, policy)
          shipment.update_column(:label_state, "generated")
          shipment.update_columns(delivery_status: :delivered)
          shipment.update_attribute(:state, Shipment::CANCELLED)
          policy&.update(claim_state: "not_started")
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/shipment_sync.rb")).to eq(["EvenBetterRuby/StateWriteOutsideModel"] * 4)
  end

  it "flags a single flag or timestamp written on another object" do
    source = <<~RUBY
      class CartAccess
        def call(locked_store, fulfillment)
          locked_store.update!(cart_access_enabled: false)
          fulfillment.update!(last_attempted_at: Time.current)
          fulfillment.update_column(:synced_at, Time.zone.now)
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/cart_access.rb")).to eq(["EvenBetterRuby/StateWriteOutsideModel"] * 3)
  end

  it "accepts flag writes with several attributes" do
    source = <<~RUBY
      class CartAccess
        def call(fulfillment)
          fulfillment.update!(last_attempted_at: Time.current, attempts: fulfillment.attempts + 1)
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/cart_access.rb")).to be_empty
  end

  it "flags another object's state written inside a model" do
    source = <<~RUBY
      class Order < ApplicationRecord
        def cancel!
          update!(state: "cancelled")
          fulfillment.update!(state: "cancelled")
        end
      end
    RUBY

    expect(offenses(source)).to eq(["EvenBetterRuby/StateWriteOutsideModel"])
  end

  it "accepts writes on self and the implicit receiver" do
    source = <<~RUBY
      class Order < ApplicationRecord
        def reopen_for_refund!
          update!(state: "refund_pending", last_error: nil)
          self.update!(state: "refund_pending")
          update_column(:enabled, false)
        end
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts writes of variables and params" do
    source = <<~RUBY
      class RecordsController < ApplicationController
        def update
          @record.update(record_params)
          @record.update!(name: params[:name])
          @record.update!(state: params[:state])
          @record.update!(enabled: enabled)
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/records_controller.rb")).to be_empty
  end
end
