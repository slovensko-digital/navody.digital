require 'rails_helper'

RSpec.feature 'OR SR document copies', js: true do
  let(:documents) do
    [
      { serialNumber: 11, name: 'Spoločenská zmluva', type: 1, pageCount: 2 },
      { serialNumber: 12, name: 'Účtovná závierka', type: 5, pageCount: 3 }
    ]
  end

  before do
    stubs = Faraday::Adapter::Test::Stubs.new
    stubs.get('/api/legal-person') do
      [200, { 'Content-Type' => 'application/json' }, {
        data: [{
          corporateBodyFullName: 'Príklad, s.r.o.', registrationNumber: '12345678',
          physicalAddressLine1: 'Testovacia 1', section: 3, insertNumber: 123, court: 2,
          fileReference: { section: 'Sro', court: 'B' }
        }]
      }.to_json]
    end
    stubs.get('/api/legal-person/documents') do
      [200, { 'Content-Type' => 'application/json' }, documents.to_json]
    end
    client = Faraday.new do |connection|
      connection.response :json
      connection.adapter :test, stubs
    end
    allow_any_instance_of(Apps::OrSrApp::ActsSubmission::BusinessActs).to receive(:client).and_return(client)
    allow(Datahub::Upvs::PublicAuthorityEdesk).to receive(:where).and_return(
      double(pluck: ['Testovací súd'])
    )
    form = UpvsSubmissions::Forms::ApplicationForDocumentCopy.new
    Upvs::FormTemplateRelatedDocument.create!(
      posp_id: form.posp_id, posp_version: form.posp_version, message_type: form.message_type,
      xslt_transformation: <<~XSL
        <xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
          <xsl:template match="/"><html><body>
            <xsl:value-of select="//*[local-name()='InternetAddress']"/>
          </body></html></xsl:template>
        </xsl:stylesheet>
      XSL
    )
    visit apps_acts_or_sr_app_acts_submissions_path
    # The consent banner is fixed to the bottom and can cover the form buttons.
    find('.cc-dismiss').click
    expect(page).not_to have_css('.cc-window')
    fill_in 'subject-search', with: 'Príklad'
    find('.autocomplete__option', text: 'Príklad, s.r.o.', wait: 5).click
    click_button 'Súhlasím a chcem pokračovať'
  end

  scenario 'correct a missing selection and email, then preview only the selected document' do
    click_button 'Pokračovať'
    expect(page).to have_text('Vyberte aspoň jednu listinu')
    find('label', text: 'Spoločenská zmluva').click
    click_button 'Pokračovať'
    click_button 'Pokračovať'
    expect(page).to have_text('Zadajte emailovú adresu')
    fill_in 'apps_or_sr_app_acts_submission_application_form_email', with: 'jana+orsr@example.com'
    click_button 'Pokračovať'
    expect(page).to have_text('Pripravené na odoslanie.')
    expect(page).to have_link('Prihlásiť sa pomocou slovensko.sk')
    within_frame('iframe') { expect(page).to have_text('jana+orsr@example.com') }
    xml = Nokogiri::XML(Upvs::Submission.sole.form).remove_namespaces!
    expect(xml.at_xpath('//LegalPerson/Codelist/CodelistItem/ItemCode').text).to eq('12345678')
    expect(xml.xpath('//Document/Name').map(&:text)).to eq(['Spoločenská zmluva'])
  end

  scenario 'selecting all documents leaves the independent newsletter verification untouched' do
    find('label', text: 'Vybrať všetky').click
    expect(page).to have_css('#acts_box input:checked', count: 2, visible: :all)
    expect(page).not_to have_css('#newsletter-form input:checked', visible: :all)
    click_button 'Pokračovať'
    click_button 'Späť'
    expect(page).to have_css('#acts_box input:checked', count: 2, visible: :all)
    expect(page).to have_checked_field('handle_all', visible: :all)
    find('label', text: 'Vybrať všetky').click
    expect(page).not_to have_css('#acts_box input:checked', visible: :all)
  end

  scenario 'return to an updated registry list when a selected document disappears' do
    find('label', text: 'Vybrať všetky').click
    click_button 'Pokračovať'
    expect(page).to have_button('Späť')
    documents.pop
    click_button 'Späť'
    expect(page).to have_css('[role="alert"]', text: 'už nie sú dostupné')
    expect(page).to have_checked_field('act_11', visible: :all)
    expect(page).not_to have_text('Účtovná závierka')
  end
end
