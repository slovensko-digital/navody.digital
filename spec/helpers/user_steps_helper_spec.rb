require 'rails_helper'

RSpec.describe UserStepsHelper, type: :helper do
  it 'shows progress for a started step and marks only its current option' do
    step = UserStep.new(status: 'started')
    expect(helper.user_step_timeline_status_modifier(step)).to eq('in-progress')
    expect(helper.user_step_switch_class(step, 'started')).to include('option--selected')
    expect(helper.user_step_switch_class(step, 'done')).not_to include('option--selected')
  end

  it 'shows an unvisited step as incomplete' do
    expect(helper.user_step_timeline_status_modifier(nil)).to eq('not-done')
  end
end
