# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::ControllerNounName do
  it "flags controllers named after a verb" do
    source = <<~RUBY
      class SyncProductVariantsController < ApplicationController
      end

      module Shipments
        class CalculateRatesController < ApplicationController
        end

        class BulkCancelController < ApplicationController
        end

        class ValidateController < ApplicationController
        end
      end
    RUBY

    expect(offenses(source, path: "app/controllers/sync_product_variants_controller.rb")).to eq(["EvenBetterRuby/ControllerNounName"] * 4)
  end

  it "accepts controllers named after a resource" do
    source = <<~RUBY
      class ProductVariantSyncsController < ApplicationController
      end

      class ExportsController < ApplicationController
      end

      class TrackingsController < ApplicationController
      end

      class CheckoutController < ApplicationController
      end

      class SyncService
      end
    RUBY

    expect(offenses(source, path: "app/controllers/product_variant_syncs_controller.rb")).to be_empty
  end
end
