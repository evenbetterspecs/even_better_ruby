# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::NamedRoute do
  it "flags routes Rails cannot name" do
    source = <<~RUBY
      Rails.application.routes.draw do
        get "shipments/:id/label" => "labels#show"
        get "shipments/:id/label", to: "labels#show"
        patch "/stores/:store_id/settings(.:format)", to: "settings#update", as: nil
      end
    RUBY

    expect(offenses(source, path: "config/routes.rb")).to eq(["EvenBetterRuby/NamedRoute"] * 3)
  end

  it "accepts named routes" do
    source = <<~RUBY
      Rails.application.routes.draw do
        root "dashboards#show"
        resources :shipments, only: :show
        get "shipments/:id/label" => "labels#show", as: :shipment_label
        get "shipments/:id/label", to: "labels#show", as: "shipment_label"
        get "exit", to: "sessions#destroy"
        get "/help/faq(.:format)" => "faqs#show"
        get "old/:id", to: redirect("/new/%{id}")
        get "older/:id" => redirect("/new/%{id}")
      end
    RUBY

    expect(offenses(source, path: "config/routes.rb")).to be_empty
  end
end
