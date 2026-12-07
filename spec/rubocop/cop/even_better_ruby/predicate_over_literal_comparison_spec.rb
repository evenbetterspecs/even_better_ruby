# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::PredicateOverLiteralComparison do
  it "flags a state compared to a string" do
    source = <<~RUBY
      class LinkQuote
        def call(quote)
          return unless quote.state == "linked"
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/link_quote.rb")).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"])
  end

  it "flags safe navigation and != comparisons" do
    source = <<~RUBY
      class SupersedeQuote
        def call(quote)
          return quote unless quote&.state == "superseded"
          return if quote.status != :expired
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/supersede_quote.rb")).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"] * 2)
  end

  it "flags attributes ending in _state or _status" do
    source = <<~RUBY
      class ClaimReason
        def call(policy, shipment, reason)
          reason ||= "claim_started" unless policy.claim_state == "not_started"
          self.class.complete_calculation(shipment) if shipment.shipment_state == "calculating"
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/claim_reason.rb")).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"] * 2)
  end

  it "flags a state compared to a constant and with the literal first" do
    source = <<~RUBY
      class ReleaseUnits
        def call(fulfillment)
          release_units(fulfillment) if fulfillment.state == BuyerInsuranceFulfillment::CANCELLED_NO_CHARGE
          fulfillment.update!(last_error: nil) if "rejected" == fulfillment.state
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/release_units.rb")).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"] * 2)
  end

  it "suggests the predicate in the message" do
    source = <<~RUBY
      class PlatformCheck
        def call(fulfillment)
          fulfillment.state == "refund pending" || fulfillment.state != BuyerInsuranceFulfillment::CANCELLED_NO_CHARGE
        end
      end
    RUBY

    messages = offenses(source, path: "app/services/platform_check.rb", field: "message")

    expect(messages).to contain_exactly(
      a_string_including("`fulfillment.refund_pending?`"),
      a_string_including("`!fulfillment.cancelled_no_charge?`")
    )
  end

  it "flags a platform name compared to a string" do
    source = <<~RUBY
      class RatesController < ApplicationController
        def index
          return if current_store.platform.name == "Shopify"
          return if store&.platform&.name == "Shopify"
          return if @platform.name == "Magento"
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/rates_controller.rb")).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"] * 3)
  end

  it "suggests the predicate on the object that owns the name" do
    source = <<~RUBY
      class PlatformCheck
        def call(store)
          store&.platform&.name == "Shopify"
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/platform_check.rb", field: "message")).to contain_exactly(a_string_including("`store&.platform&.shopify?`"))
  end

  it "flags an association id compared to a record's id" do
    source = <<~RUBY
      class Store < ApplicationRecord
        def shopify_store?
          return false unless active?

          platform_id == Platform.shopify.id
        end

        def sync_shopify(store)
          store.platform_id == Platform.shopify.id
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/platform_check.rb", field: "message")).to contain_exactly(
      a_string_including("`platform.shopify?`"),
      a_string_including("`store.platform.shopify?`")
    )
  end

  it "flags an implicit state inside a model" do
    source = <<~RUBY
      class Quote < ApplicationRecord
        def finish
          close if state == "linked"
        end
      end
    RUBY

    expect(offenses(source)).to eq(["EvenBetterRuby/PredicateOverLiteralComparison"])
  end

  it "accepts the predicate that wraps the comparison" do
    source = <<~RUBY
      class Quote < ApplicationRecord
        def linked? = state == "linked"

        def superseded?
          state == "superseded"
        end
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts attributes that are not a state or a name" do
    source = <<~RUBY
      class RatesController < ApplicationController
        def index
          return if params[:surface] == "cart"
          return if request.method == "GET"
          return if ENV["CHECKOUT_RATES"] == "true"
          return if shipment.to_s == "draft"
          return if fulfillment["state"] == "linked"
          return if response.status == 200
          return if response.code == "200"
          return if name == "Shopify"
          return if quote.state == other.state
          return if store.platform == Platform
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/rates_controller.rb")).not_to include("EvenBetterRuby/PredicateOverLiteralComparison")
  end

  it "accepts class names, API data and objects without predicates" do
    source = <<~RUBY
      class PackageSync
        def call(packageable, shipment, order, intent, stripe_subscription)
          return if packageable&.class&.name == "FlatRateBox"
          return if Platform.name == "Platform"
          return if shipment.type == "Shipments::External"
          return if order.fulfillment_order_status == "IN_PROGRESS"
          return if aasm(:fraud).from_state == :neutral
          return if columns_hash[column].type == :jsonb
          return if intent.status == "requires_action"
          return if setup_intent.next_action&.type == "use_stripe_sdk"
          return if stripe_subscription.latest_invoice.status == "paid"
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/package_sync.rb")).not_to include("EvenBetterRuby/PredicateOverLiteralComparison")
  end

  it "accepts case/when on a state" do
    source = <<~RUBY
      class QuoteLabel
        def call(quote)
          case quote.state
          when "linked" then "Linked"
          end
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/quote_label.rb")).to be_empty
  end
end
