# frozen_string_literal: true

RSpec.describe RuboCop::Cop::EvenBetterRuby::QueryOutsideModel do
  it "flags a fixed value on a state or flag column and suggests a scope name" do
    source = <<~RUBY
      Report.where(state: "fetching")
      stores.where(is_active: false).any?
      DefaultPlan.where(display: true)
      Company.where(id: ids).where.not(hubspot_company_id: nil)
      Company.where(fraud_state: ELIGIBLE_FRAUD_STATES)
      Policy.where(created_at: LAUNCH_FLOOR..)
      reports.where(job_type: %w[product_upload bulk_product_upload])
      Report.find_by(state: ["pending", "fetching"], bulk_operation_id:)
      Policy.joins(:shipment).where(shipments: {insurance_requested_by_buyer: true})
    RUBY

    messages = offenses(source, path: "app/jobs/sync_job.rb", field: "message")

    expect(messages).to eq([
      '`state: "fetching"` is a rule, not a lookup: name it as a scope on the model (e.g. `.fetching`).',
      "`is_active: false` is a rule, not a lookup: name it as a scope on the model (e.g. `.not_active`).",
      "`display: true` is a rule, not a lookup: name it as a scope on the model (e.g. `.display`).",
      "`hubspot_company_id: nil` is a rule, not a lookup: name it as a scope on the model.",
      "`fraud_state: ELIGIBLE_FRAUD_STATES` is a rule, not a lookup: name it as a scope on the model.",
      "`created_at: LAUNCH_FLOOR..` is a rule, not a lookup: name it as a scope on the model.",
      "`job_type: %w[product_upload bulk_product_upload]` is a rule, not a lookup: name it as a scope on the model.",
      '`state: ["pending", "fetching"]` is a rule, not a lookup: name it as a scope on the model.',
      "`insurance_requested_by_buyer: true` is a rule, not a lookup: name it as a scope on the model " \
      "(e.g. `.insurance_requested_by_buyer`)."
    ])
  end

  it "flags magic ids, natural keys and constants on identifier columns" do
    source = <<~RUBY
      shipments.find_by(last_status_message_id: 12)
      status_records.where(status_message_id: [9, 107, 140])
      StatusMessage.where.not(id: 198)
      CourierAccount.where(umbrella_name: "USPS", company_id: user.company_id)
      Platform.find_by(name: "Sellbrite")
      Company.where(external_company_id: PARTNER_COMPANY_IDS)
      automation.rules.find_or_initialize_by(automation_rule_id: 9)
    RUBY

    expect(offenses(source, path: "app/controllers/tracking_controller.rb")).to eq(["EvenBetterRuby/QueryOutsideModel"] * 7)
  end

  it "flags personal data written as a literal" do
    source = <<~RUBY
      User.find_by(email: "someone@example.com")
      Address.where(phone_number: "+15550100")
    RUBY

    expect(offenses(source, path: "lib/tasks/cleanup.rake", field: "message")).to eq([
      'Personal data does not belong in code: `email: "someone@example.com"`.',
      'Personal data does not belong in code: `phone_number: "+15550100"`.'
    ])
  end

  it "flags SQL strings that are more than a comparison with input" do
    source = <<~RUBY
      fulfillments.where("buyer_insurance_fulfillments.metadata->>'units_taken_at' IS NULL")
      shipments.where("handover_options.category = 'pickup'")
      reports.where("failure > ?", 0)
      stores.where("infos->>'shopify_bfs' = ?", "true")
      User.where("lower(email) = ?", email.downcase)
      stores.where("x = \#{value}")
    RUBY

    expect(offenses(source, path: "app/services/reconcile.rb")).to eq(["EvenBetterRuby/QueryOutsideModel"] * 6)
  end

  it "accepts lookups by values from input" do
    source = <<~RUBY
      User.find_by(id: user_id)
      Shipment.find_by!(external_shipment_id: params[:external_shipment_id])
      Shipment.where(id: ids)
      stores.where(company_id: params[:company_id]) if params[:company_id].present?
      products.where(store_id: store&.id, identifier: identifiers)
      shipments.where(created_at: month_start...month_start.next_month)
      shipments.where("shipments.updated_at >= ?", params[:updated_at_from])
      couriers.where("company_id = :company_id OR owner_id = :owner_id", company_id: company_id, owner_id: owner.id)
      shipments.exists?
    RUBY

    expect(offenses(source, path: "app/services/shipment_filter.rb")).to be_empty
  end

  it "accepts queries in models, query objects and finders" do
    source = <<~RUBY
      class Widget < ApplicationRecord
        scope :inactive, -> { where(is_active: false) }
      end
    RUBY

    expect(offenses(source, path: "app/models/widget.rb")).to be_empty
    expect(offenses(source, path: "app/queries/widget_query.rb")).to be_empty
    expect(offenses(source, path: "app/finders/widgets_finder.rb")).to be_empty
  end

  it "reports a chain longer than the max once, as info" do
    source = <<~RUBY
      Store.shopify.active
        .joins(:company).merge(Company.active)
        .where(username: shop_domain)
        .exists?
      Store.joins(:company).where(company_id: id).order(:id).where(username: name).first
      Company.where(id: ids).where.not(hubspot_company_id: hubspot_id)
    RUBY

    found = offenses(source, path: "app/controllers/check_widgets_controller.rb", field: "message")

    expect(found).to eq([
      "3 query steps in one chain: extract a scope or a query object.",
      "3 query steps in one chain: extract a scope or a query object."
    ])
    expect(offenses(source, path: "app/controllers/check_widgets_controller.rb", field: "severity")).to eq(["info", "info"])
  end
end
