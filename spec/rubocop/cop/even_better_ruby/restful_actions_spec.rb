# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::RestfulActions do
  it "flags public non-RESTful actions" do
    source = <<~RUBY
      class ProductVariantsController < ApplicationController
        def index
        end

        def sync
        end

        def related_shipments
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/product_variants_controller.rb")).to eq(["EvenBetterRuby/RestfulActions"] * 2)
  end

  it "flags actions of namespaced controllers" do
    source = <<~RUBY
      module Api
        class ShipmentsController < ApplicationController
          def shopify_changes_seen
          end
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/api/shipments_controller.rb")).to eq(["EvenBetterRuby/RestfulActions"])
  end

  it "accepts the seven RESTful actions" do
    source = <<~RUBY
      class ProductsController < ApplicationController
        def index; end
        def show; end
        def new; end
        def create; end
        def edit; end
        def update; end
        def destroy; end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/products_controller.rb")).to be_empty
  end

  it "accepts private and protected methods" do
    source = <<~RUBY
      class ProductsController < ApplicationController
        def show
        end

        private def load_product
        end

        def set_store
        end
        private :set_store

        protected

        def authorize_store
        end

        private

        def product_params
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/products_controller.rb")).to be_empty
  end

  it "flags methods after a public section" do
    source = <<~RUBY
      class ProductsController < ApplicationController
        private

        def product_params
        end

        public

        def export
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/products_controller.rb")).to eq(["EvenBetterRuby/RestfulActions"])
  end

  it "accepts classes that are not controllers" do
    source = <<~RUBY
      class ProductSync
        def sync
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/concerns/product_sync.rb")).to be_empty
  end

  it "flags routes to non-RESTful actions" do
    source = <<~RUBY
      Rails.application.routes.draw do
        post "shipments/:id/shopify_changes/seen" => "shipments#shopify_changes_seen"
        get "shipments/:id/related", to: "shipments#related_shipments"

        resources :product_variants do
          member do
            post :sync
          end

          collection do
            get :search
          end

          get :preview
          patch :archive, on: :member
        end
      end
    RUBY

    expect(offenses(source, path: "config/routes.rb") - ["EvenBetterRuby/NamedRoute"]).to eq(["EvenBetterRuby/RestfulActions"] * 6)
  end

  it "accepts routes to RESTful actions" do
    source = <<~RUBY
      Rails.application.routes.draw do
        resources :product_variants, only: %i[index show]
        post "shipments/:id/shopify_change_acknowledgements" => "shopify_change_acknowledgements#create"
        get "up", to: "rails/health#show"
        get "old", to: redirect("/new")

        resources :product_variants do
          resource :sync, only: :create, controller: "product_variant_syncs"
          member do
            get :show
          end
        end
      end
    RUBY

    expect(offenses(source, path: "config/routes/api_v1.rb") - ["EvenBetterRuby/NamedRoute"]).to be_empty
  end
end
