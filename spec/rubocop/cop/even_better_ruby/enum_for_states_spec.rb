# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::EnumForStates do
  it "flags a state list backing an inclusion validation" do
    source = <<~RUBY
      class BuyerInsuranceQuote < ApplicationRecord
        STATES = %w[quoted superseded linked mismatched expired].freeze

        validates :state, inclusion: {in: STATES}
      end
    RUBY

    expect(offenses(source, path: "app/models/buyer_insurance_quote.rb")).to eq(["EvenBetterRuby/EnumForStates"])
  end

  it "suggests an enum for the validated attribute" do
    source = <<~RUBY
      class Chunk < ActiveRecord::Base
        PROCESSING_STATUSES = [:pending, :done].freeze

        validates_inclusion_of :processing_status, in: PROCESSING_STATUSES
      end
    RUBY

    expect(offenses(source, path: "lib/chunk.rb", field: "message")).to contain_exactly(
      a_string_including("`enum :processing_status, {...}`")
    )
  end

  it "reports a multi-line list on the constant's first line only" do
    source = <<~RUBY
      class BuyerInsuranceFulfillment < ApplicationRecord
        STATES = %W[
          pending
          refund_pending
        ].freeze

        validates :state, presence: true, inclusion: {in: STATES}
      end
    RUBY

    expect(offenses(source, field: "location")).to eq([{"start_line" => 2, "start_column" => 3, "last_line" => 2, "last_column" => 8, "length" => 6, "line" => 2, "column" => 3}])
  end

  it "flags a list in a model under app/models whatever its superclass" do
    source = <<~RUBY
      class Shipments::Archive < Shipment
        STATES = %w[pending done].freeze

        validates :state, inclusion: {in: STATES}
      end
    RUBY

    expect(offenses(source, path: "app/models/shipments/archive.rb")).to eq(["EvenBetterRuby/EnumForStates"])
  end

  it "accepts a list when the attribute has an enum" do
    source = <<~RUBY
      class Quote < ApplicationRecord
        STATES = %w[quoted linked].freeze
        STATUSES = %w[open closed].freeze

        enum :state, STATES.index_with(&:itself)
        enum status: {open: "open", closed: "closed"}

        validates :state, inclusion: {in: STATES}
        validates :status, inclusion: {in: STATUSES}
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts subset lists not used in an inclusion validation" do
    source = <<~RUBY
      class BuyerInsuranceFulfillment < ApplicationRecord
        CHARGED_CANCELLED_STATES = %w[refund_pending refund_failed].freeze

        scope :charged_cancelled, -> { where(state: CHARGED_CANCELLED_STATES) }
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts other constant names and non-literal lists" do
    source = <<~RUBY
      class Shipment < ApplicationRecord
        KINDS = %w[parcel document].freeze
        CANCELLED_STATES = [102, 103].freeze

        validates :kind, inclusion: {in: KINDS}
        validates :state, inclusion: {in: CANCELLED_STATES}
      end
    RUBY

    expect(offenses(source)).to be_empty
  end

  it "accepts lists outside models" do
    source = <<~RUBY
      class QuoteForm
        include ActiveModel::Validations

        STATES = %w[quoted linked].freeze

        validates :state, inclusion: {in: STATES}
      end
    RUBY

    expect(offenses(source, path: "app/forms/quote_form.rb")).to be_empty
  end
end
