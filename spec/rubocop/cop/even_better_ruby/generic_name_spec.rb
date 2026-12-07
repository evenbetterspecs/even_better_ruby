# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::GenericName do
  it "flags generic local variables and block parameters" do
    source = <<~RUBY
      class VoidBuyerInsurance
        def call(purchase, fulfillment_id)
          row = BuyerInsuranceFulfillment.find_by(id: fulfillment_id)
          purchase.buyer_insurance_fulfillments.find_each { |row| row.void! }
          @data = row.metadata
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/void_buyer_insurance.rb")).to eq(["EvenBetterRuby/GenericName"] * 3)
  end

  it "flags generic method parameters" do
    source = <<~RUBY
      class VoidBuyerInsurance
        def self.call(row)
          new(row).call
        end

        def initialize(row, data: nil)
          @fulfillment = row
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/void_buyer_insurance.rb")).to eq(["EvenBetterRuby/GenericName"] * 3)
  end

  it "accepts rows of CSV files and spreadsheets" do
    source = <<~RUBY
      class ImportProducts
        def call(path, sheet, rows)
          CSV.foreach(path, headers: true) { |row| import(row) }
          CSV.parse(File.read(path)).each { |row| import(row) }
          sheet.each_row_streaming { |row| import(row) }
          rows.each_with_index { |row, index| import(row) }
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/import_products.rb")).to be_empty
  end

  it "flags records built through an association" do
    source = <<~RUBY
      class ChargeShipment
        def call(shipment)
          record = shipment.transaction_records.new(amount: 10)
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/charge_shipment.rb")).to eq(["EvenBetterRuby/GenericName"])
  end

  it "accepts specific and underscored names" do
    source = <<~RUBY
      class VoidBuyerInsurance
        def call(purchase)
          fulfillment = purchase.buyer_insurance_fulfillments.first
          purchase.fulfillments.each_with_object({}) { |(_id, _row), memo| memo }
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/void_buyer_insurance.rb")).to be_empty
  end

  it "accepts names that follow the method or the collection" do
    source = <<~RUBY
      class ExportRecords
        def parse_row(row)
        end

        def call(records, ids)
          records.each { |record| record.save! }
          ids.each_with_object({}) { |id, res| res[id] = true }
          ids.inject(0) { |obj, id| obj + id }
        end
      end
    RUBY

    expect(offenses(source, path: "app/services/export_records.rb")).to be_empty
  end

  it "accepts the record of Rails validators" do
    source = <<~RUBY
      class HtmlSanitizationValidator < ActiveModel::EachValidator
        def validate_each(record, attribute, value)
        end
      end
    RUBY

    expect(offenses(source, path: "app/validators/html_sanitization_validator.rb")).to be_empty
  end
end
