require 'rails_helper'

RSpec.feature 'Browser flows', js: true do
  before do
    clear_mail_deliveries
    allow(Altcha).to receive(:hmac_key).and_return('browser-test-key')
    page.current_window.resize_to(1280, 960)
  end

  def open_email_link
    perform_enqueued_jobs
    expect(ActionMailer::Base.deliveries.size).to eq(1)
    # Test mail uses localhost:3000; Selenium runs on a random port.
    visit URI.parse(link_in_last_email).request_uri
  end

  def solve_altcha
    find('altcha-widget label', text: 'Nie som robot').click
    expect(page).to have_css('altcha-widget', text: 'Overené', wait: 10)
  end

  def consume_altcha_solution
    solve_altcha
    solution = find('input[name="altcha"]', visible: :all).value
    expect(AltchaSolution.verify_and_save(solution)).to be(true)
  end

  scenario 'search, open a journey and read the first step' do
    journey = create(:journey, title: 'Vybavenie pasu')
    step = create(:step, journey: journey, title: 'Príprava dokladov')

    visit root_path
    fill_in 'q', with: 'Vybavenie'
    click_button 'Hľadať'
    click_link journey.title
    click_link 'Ďalší krok'
    expect(page).to have_current_path(journey_step_path(journey, step))
    expect(page).to have_text(step.title)
  end

  scenario 'sign in with an email alias, save progress and sign out' do
    allow(OmniAuth.config).to receive(:test_mode).and_return(false)
    user = create(:user, email: 'jana+navody@example.com')
    journey = create(:journey)
    step = create(:step, journey: journey)
    task = create(:task, step: step)
    visit new_session_path
    within('#login-email') do
      fill_in 'email', with: user.email
      click_button 'Prihlásiť sa e-mailom'
    end
    expect(page).to have_text(user.email)
    open_email_link
    expect(page).to have_css('.user-info', text: user.email)

    visit journey_step_path(journey, step)
    find('label', text: task.title).click
    expect(page).to have_text('Vybavené!')
    page.refresh
    expect(page).to have_checked_field(task.title, visible: :all)
    find('label', text: task.title).click
    expect(page).to have_link('Označiť ako vybavené')
    click_link user.email
    click_link 'Odhlásiť'
    expect(page).to have_css('.user-info', text: 'Prihlásiť')
  end

  scenario 'keep the spam check in the site style' do
    visit '/notifikacie'
    expect(page).to have_css('altcha-widget label', minimum: 2)

    styles = page.evaluate_script(<<~JS)
      (() => {
        const widget = document.querySelector('#newsletter-form altcha-widget');
        const box = widget.querySelector('.altcha');
        const form = document.querySelector('.notification-subscription-group form');
        return {
          background: getComputedStyle(box).backgroundColor,
          textFollowsFooter: getComputedStyle(box).color === getComputedStyle(widget.parentElement).color,
          gap: form.querySelector('[type=submit]').getBoundingClientRect().top -
            form.querySelector('altcha-widget').getBoundingClientRect().bottom
        };
      })()
    JS

    expect(styles['background']).to eq('rgba(0, 0, 0, 0)')
    expect(styles['textFollowsFooter']).to be(true)
    expect(styles['gap']).to be >= 8
  end

  scenario 'open the mobile menu and navigate to notifications' do
    page.current_window.resize_to(390, 844)
    visit root_path
    within('header') do
      click_button 'Menu'
      click_link 'Užitočné notifikácie'
    end
    expect(page).to have_text('Aktivujte si užitočné notifikácie na email')
  end

  scenario 'change the login reminder in admin and verify the public journey' do
    journey = create(:journey)
    create(:step, journey: journey)
    visit journey_path(journey)
    expect(page).to have_text('Aby ste na nič nezabudli')
    visit "#{page.server_url.sub('://', '://admin:admin@')}#{edit_admin_journey_path(journey)}"
    find('label[for="journey_show_login_reminder"]').click
    expect(page).to have_unchecked_field('journey_show_login_reminder', visible: :all)
    click_button 'Aktualizovať Journey'
    expect(page).to have_current_path(admin_journeys_path)
    visit journey_path(journey)
    expect(page).to have_text(journey.title)
    expect(page).not_to have_text('Aby ste na nič nezabudli')
  end

  scenario 'expand an FAQ after navigating away and back' do
    faq = create(:page, :faq, title: 'Kde nájdem doklady?', content: 'V priehradke.')
    visit root_path
    click_link 'Časté otázky'
    expect(page).to have_current_path(faqs_path)
    page.go_back
    expect(page).to have_current_path(root_path)
    click_button faq.title
    expect(page).to have_text(faq.content)
  end

  scenario 'confirm a notification subscription using the widget and the emailed link' do
    visit notification_subscription_groups_path
    within('#new_subscription_notification_group') do
      find('label', text: 'Chcem dostávať upozornenia k voľbám').click
      fill_in 'Emailová adresa', with: 'jana@example.com'
      solve_altcha
      click_button 'Chcem dostávať tieto notifikácie'
    end
    expect(page).to have_text('odkaz na potvrdenie odberu')
    open_email_link
    expect(page).to have_text('Aktivovali ste si užitočné notifikácie')
    expect(NotificationSubscription.find_by!(email: 'jana@example.com', type: 'VoteSubscription').confirmed_at).to be_present
  end

  scenario 'subscribe to two upcoming journeys without replacing the first subscription' do
    journeys = create_list(:journey, 2, published_status: 'BLANK', description: '')
    links = journeys.map do |journey|
      visit journey_path(journey)
      within('#new_subscription_notification_group') do
        find('label', text: 'Chcem odoberať informácie k tomuto návodu').click
        find('label', text: 'Chcem odoberať pravidelné novinky').click
        fill_in 'Emailová adresa', with: 'jana@example.com'
        solve_altcha
        click_button 'Chcem dostávať tieto notifikácie'
      end
      expect(page).to have_text('odkaz na potvrdenie odberu')
      perform_enqueued_jobs
      URI.parse(link_in_last_email).request_uri
    end
    subscriptions = NotificationSubscription.where(email: 'jana@example.com', type: 'BlankJourneySubscription')
    expect(subscriptions.pluck(:journey_id)).to match_array(journeys.map(&:id))
    expect(subscriptions.pluck(:confirmation_token).uniq.size).to eq(2)
    visit links.last
    expect(page).to have_text('Chcem odoberať pravidelné novinky')
    expect(subscriptions.where.not(confirmed_at: nil).pluck(:journey_id)).to eq([journeys.last.id])
    visit links.first
    expect(page).to have_text('Aktivovali ste si užitočné notifikácie')
    expect(page).not_to have_text('Chcem odoberať pravidelné novinky')
    expect(subscriptions.where.not(confirmed_at: nil).count).to eq(2)
    expect(NotificationSubscription.where(type: 'NewsletterSubscription').sole.confirmed_at).to be_present
  end

  scenario 'retry a journey subscription after the server rejects a reused solution' do
    journey = create(:journey, description: '<notification-subscription types="BlankJourneySubscription" />')
    visit journey_path(journey)
    within('#new_subscription_notification_group') do
      fill_in 'Emailová adresa', with: 'jana@example.com'
      consume_altcha_solution
      click_button 'Chcem dostávať tieto notifikácie'
    end
    expect(page).to have_css('.altcha-error', text: 'robot')
    within('#new_subscription_notification_group') do
      expect(page).to have_field('Emailová adresa', with: 'jana@example.com')
      solve_altcha
      click_button 'Chcem dostávať tieto notifikácie'
    end
    expect(page).to have_text('odkaz na potvrdenie odberu')
    open_email_link
    expect(page).to have_text('Aktivovali ste si užitočné notifikácie')
    expect(NotificationSubscription.sole.journey).to eq(journey)
  end

  scenario 'retry and submit only the second notification form on a journey' do
    journey = create(:journey, description: <<~HTML)
      <notification-subscription types="VoteSubscription,NewsletterSubscription"></notification-subscription>
      <notification-subscription types="BlankJourneySubscription,NewsletterSubscription"></notification-subscription>
    HTML
    visit journey_path(journey)
    first_group, second_group = all('.notification-subscription-group', count: 2)
    within(second_group) do
      find('label', text: 'Chcem odoberať informácie k tomuto návodu').click
      fill_in 'Emailová adresa', with: 'jana@example.com'
      consume_altcha_solution
      click_button 'Chcem dostávať tieto notifikácie'
      expect(page).to have_css('.altcha-error', text: 'robot')
      expect(page).to have_checked_field('Chcem odoberať informácie k tomuto návodu', visible: :all)
      solve_altcha
      click_button 'Chcem dostávať tieto notifikácie'
      expect(page).to have_text('odkaz na potvrdenie odberu')
    end
    within(first_group) do
      expect(page).to have_unchecked_field('Chcem dostávať upozornenia k voľbám', visible: :all)
      expect(page).to have_field('Emailová adresa', with: '')
    end
    expect(NotificationSubscription.sole.journey).to eq(journey)
  end

  scenario 'offer a fresh newsletter challenge when the server rejects a reused solution' do
    visit root_path
    within('#newsletter-form') do
      fill_in 'email', with: 'jana@example.com'
      consume_altcha_solution
      click_button 'Prihlásiť'
    end
    expect(page).to have_css('#newsletter-warning', text: 'robot')
    expect(AltchaSolution.count).to eq(1)
    within('#newsletter-form') { solve_altcha }
  end

  scenario 'retry newsletter signup after the provider fails without reloading the page' do
    attempts = 0
    allow(EmailService).to receive(:subscribe_to_newsletter_with_doi) do
      attempts += 1
      raise Faraday::TimeoutError if attempts == 1
    end
    visit root_path
    within('#newsletter-form') do
      fill_in 'email', with: 'jana@example.com'
      solve_altcha
      click_button 'Prihlásiť'
    end
    expect(page).to have_text('Nepodarilo sa prihlásiť na odber noviniek')
    within('#newsletter-form') do
      expect(page).to have_field('email', with: 'jana@example.com')
      solve_altcha
      click_button 'Prihlásiť'
    end
    expect(page).to have_css('#newsletter-success', text: 'Zaslali sme vám potvrdzujúci email')
    expect(page).not_to have_css('#newsletter-warning')
  end

  scenario 'subscribe from the footer with a real ALTCHA solution' do
    contacts = instance_double(Brevo::ContactsApi)
    allow(Brevo::ContactsApi).to receive(:new).and_return(contacts)
    allow(contacts).to receive(:get_lists).and_return(
      Brevo::GetLists.new(count: 1, lists: [{ id: 42, name: 'NewsletterSubscription' }])
    )
    allow(contacts).to receive(:create_doi_contact)
    allow(ActionMailer::Base).to receive(:default_url_options).and_return(host: 'navody.example.com', protocol: 'https')
    visit root_path
    within('#newsletter-form') do
      fill_in 'email', with: 'jana@example.com'
      solve_altcha
      click_button 'Prihlásiť'
    end
    expect(page).to have_css('#newsletter-success', text: 'Zaslali sme vám potvrdzujúci email')
    expect(contacts).to have_received(:create_doi_contact).with(have_attributes(
      email: 'jana@example.com', include_list_ids: [42], redirection_url: 'https://navody.example.com/newsletter/confirmed'
    ))
    expect(AltchaSolution.count).to eq(1)
  end

  scenario 'warn before leaving a submission with a pending download' do
    visit test_submissions_path
    filename = find_field('attachment_1_filename').value
    content = Base64.decode64(find_field('attachment_1_content_encoded').value)
    fill_in 'callback_url', with: root_path
    click_button 'Podať'
    click_button 'Súbory chcem len stiahnuť'
    dismiss_confirm(/nestiahli všetky potrebné súbory/) { click_link 'Pokračovať na ďalšie inštrukcie' }
    expect(page).to have_link('Stiahnuť súbor')
    click_link 'Stiahnuť súbor'
    file = Pathname.new(BrowserDownloads::DIRECTORY).join(filename)
    Selenium::WebDriver::Wait.new(timeout: 5).until { file.file? }
    expect(file.binread).to eq(content)
    click_link 'Pokračovať na ďalšie inštrukcie'
    expect(page).to have_current_path(root_path)
  end
end
