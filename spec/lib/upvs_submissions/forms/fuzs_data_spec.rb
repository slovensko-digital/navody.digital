require 'rails_helper'

RSpec.describe UpvsSubmissions::Forms::FuzsData do
  let(:cin) { '36421928' }

  let(:address) do
    {
      'street' => 'Jakubovo námestie', 'regNumber' => 0, 'buildingNumber' => '15', 'postalCodes' => ['81109'],
      'municipality' => { 'value' => 'Bratislava - mestská časť Staré Mesto' },
      'country' => { 'value' => 'Slovenská republika' }
    }
  end

  let(:company_type) { { 'value' => 'Spoločník v.o.s. / s.r.o.', 'code' => '99', 'codelistCode' => 'CL010109' } }

  let(:person) do
    {
      'stakeholderType' => company_type, 'validFrom' => '2019-06-04', 'address' => address,
      'personName' => { 'formatedName' => 'Ing. Marek Prekop', 'prefixes' => ['Ing.'], 'givenNames' => ['Marek'], 'familyNames' => ['Prekop'] }
    }
  end

  let(:company) do
    { 'stakeholderType' => company_type, 'validFrom' => '2019-06-04', 'address' => address, 'identifier' => 'Neuvedené', 'fullName' => 'LAGEMAN a.s.' }
  end

  let(:rpo2_organization) do
    { 'id' => 1, 'data' => { 'sourceRegister' => { 'value' => { 'value' => 'Obchodný register' } }, 'stakeholders' => [person, company] } }
  end

  let(:corporate_body) do
    {
      'name' => 'Test s.r.o.', 'street' => 'Jakubovo námestie', 'building_number' => '15', 'reg_number' => 0,
      'postal_code' => '81109', 'municipality' => 'Bratislava - mestská časť Staré Mesto', 'country' => 'Slovenská republika',
      'registration_office' => 'Okresný súd Bratislava I', 'registration_number' => 'Sro/137874/B',
      'rpo2_organizations' => [rpo2_organization]
    }
  end

  before do
    stub_const('ENV', ENV.to_hash.merge('DATAHUB_URL' => 'https://datahub.test', 'DATAHUB_ACCESS_TOKEN' => 'token'))

    CodeList::Court.create!(name: 'Bratislava I')
    CodeList::Currency.create!(code: 'EUR', value: 'euro')
    CodeList::Country.create!(value: 'Slovenská republika', identifier: 703)
    CodeList::Municipality.create!(value: 'Bratislava - mestská časť Staré Mesto', identifier: 1)

    allow(Faraday).to receive(:get) { double(body: corporate_body.to_json) }

    deposit = { 'deposit' => 2500, 'deposit_currency' => 'EUR', 'paid_deposit' => 2500, 'paid_deposit_currency' => 'EUR' }
    allow(OrSrRecordFetcher).to receive(:get_document).and_return(:or_sr_document)
    allow(OrSrRecordFetcher).to receive(:get_stakeholders_deposit_entries).and_return([{ 'name' => 'Ing. Marek Prekop' }.merge(deposit), { 'name' => 'LAGEMAN a.s.' }.merge(deposit)])
    allow(OrSrRecordFetcher).to receive(:get_stakeholders_identifiers_status).and_return({ ok: ['Ing. Marek Prekop', 'LAGEMAN a.s.'], missing: [] })
    allow(OrSrRecordFetcher).to receive(:get_stakeholders).and_return(['Ing. Marek Prekop', 'LAGEMAN a.s.'])
  end

  def build
    described_class.new(cin: cin)
  end

  it 'requests the corporate body from datahub with RPO V2 organizations expanded' do
    build

    expect(Faraday).to have_received(:get).with(/expand=rpo2_organizations/)
    expect(Faraday).not_to have_received(:get).with(/expand=rpo_organizations/)
  end

  it 'loads currently valid stakeholders from the RPO V2 organization' do
    stakeholders = build.stakeholders

    expect(stakeholders.map(&:name)).to eq(['Ing. Marek Prekop', 'LAGEMAN a.s.'])
    expect(stakeholders.first).to be_is_person
    expect(stakeholders.first.person_given_names).to eq(['Marek'])
    expect(stakeholders.first.person_family_names).to eq(['Prekop'])
    expect(stakeholders.first.person_prefixes).to eq(['Ing.'])
    expect(stakeholders.last).not_to be_is_person
    expect(stakeholders.last.cin).to be_nil
  end

  it 'derives prefixes and postfixes from the formatted name of a person without titles' do
    untitled = person.merge('personName' => { 'formatedName' => 'Ján Novák', 'givenNames' => ['Ján'], 'familyNames' => ['Novák'] })
    rpo2_organization['data']['stakeholders'] = [untitled, company]
    deposit = { 'deposit' => 2500, 'deposit_currency' => 'EUR', 'paid_deposit' => 2500, 'paid_deposit_currency' => 'EUR' }
    allow(OrSrRecordFetcher).to receive(:get_stakeholders_identifiers_status).and_return({ ok: ['Ján Novák', 'LAGEMAN a.s.'], missing: [] })
    allow(OrSrRecordFetcher).to receive(:get_stakeholders_deposit_entries).and_return([{ 'name' => 'Ján Novák' }.merge(deposit), { 'name' => 'LAGEMAN a.s.' }.merge(deposit)])

    stakeholder = build.stakeholders.first

    expect(stakeholder).to be_is_person
    expect(stakeholder.person_given_names).to eq(['Ján'])
    expect(stakeholder.person_family_names).to eq(['Novák'])
    expect(stakeholder.person_prefixes).to eq([])
    expect(stakeholder.person_postfixes).to eq([])
    expect(stakeholder.name).to eq('Ján Novák')
  end

  it 'maps the stakeholder address' do
    address = build.stakeholders.first.address

    expect(address.street).to eq('Jakubovo námestie')
    expect(address.number).to eq('15')
    expect(address.postal_code).to eq('81109')
    expect(address.municipality).to eq('Bratislava - mestská časť Staré Mesto')
    expect(address.country).to eq('Slovenská republika')
  end

  it 'skips stakeholders that are no longer valid' do
    rpo2_organization['data']['stakeholders'] << company.merge('fullName' => 'Old a.s.', 'validTo' => '2020-01-01')

    expect(build.stakeholders.map(&:name)).to eq(['Ing. Marek Prekop', 'LAGEMAN a.s.'])
  end

  it 'skips stakeholders of other types' do
    manager = person.merge('stakeholderType' => { 'value' => 'Vedúci organizačnej zložky', 'code' => '15' })
    rpo2_organization['data']['stakeholders'] << manager

    expect(build.stakeholders.size).to eq(2)
  end

  it 'ignores terminated organizations' do
    terminated = { 'id' => 2, 'data' => { 'termination' => '2015-01-01', 'stakeholders' => [] } }
    corporate_body['rpo2_organizations'] = [terminated, rpo2_organization]

    expect(build.stakeholders.size).to eq(2)
  end

  it 'fails when there is not exactly one effective organization' do
    corporate_body['rpo2_organizations'] = [rpo2_organization, rpo2_organization.merge('id' => 2)]

    expect { build }.to raise_error(described_class::FuzsError)
  end
end
