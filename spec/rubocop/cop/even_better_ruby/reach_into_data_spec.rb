# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::ReachIntoData do
  it "flags digging into another object's data" do
    source = <<~RUBY
      class ShopifyChangesPresenter
        def seen?
          @shipment.shopify_order_data&.dig("shopify_order_id").to_s.strip.empty?
        end

        def reference(order)
          (order.try(:shopify_order_data)&.dig(:shopify_order_id) || order.id).to_s
        end

        def events(store)
          store.webhook_settings["subscribed_events"]
        end
      end
    RUBY

    expect(offenses(source, path: "app/presenters/shopify_changes_presenter.rb")).to eq(["EvenBetterRuby/ReachIntoData"] * 3)
  end

  it "flags merging into another object's data" do
    source = <<~RUBY
      class VoidInsurance
        def call(fulfillment)
          fulfillment.update!(metadata: fulfillment.metadata.merge("insureship_void_failed_at" => Time.current.iso8601))
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/void_insurance.rb")).to eq(["EvenBetterRuby/ReachIntoData"])
  end

  it "accepts the owner reading its own data" do
    source = <<~RUBY
      class Shipment < ApplicationRecord
        def shopify_order_id
          shopify_order_data&.dig("shopify_order_id") || self.shopify_order_data["id"]
        end
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts plain hashes and responses" do
    source = <<~RUBY
      class OrdersController < ApplicationController
        def create
          data = JSON.parse(request.body.read)
          data.dig("order", "id")
          params.dig(:order, :id)
          response.shipping_data["id"]
          Rails.application.credentials.dig(:shopify, :key)
          shipment.shopify_order_data
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/orders_controller.rb")).not_to include("EvenBetterRuby/ReachIntoData")
  end
end
