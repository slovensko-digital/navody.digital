class HealthController < ApplicationController

  def index
    check_database(ApplicationRecord, :writing)
    check_database(DatahubRecord, :reading)
    render json: {status: "ok"}, status: :ok
  rescue StandardError
    render json: {status: "fail"}, status: :internal_server_error
  end

  private

  def check_database(model, role)
    ActiveRecord::Base.connected_to(role: role) do
      model.with_connection { |connection| connection.execute('SELECT 1') }
    end
  end
end
