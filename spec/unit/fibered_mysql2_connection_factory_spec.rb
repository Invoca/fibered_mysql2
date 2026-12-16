# frozen_string_literal: true

require_relative '../../lib/fibered_mysql2/fibered_mysql2_connection_factory'

RSpec.describe FiberedMysql2::FiberedMysql2ConnectionFactory do
  # Like Mysql2::Result, which Rails 8.0 frees once it has read the rows.
  let(:stub_mysql_client_result) { Struct.new(:fields, :to_a) { def free; end }.new([], []) }

  describe "#fibered_mysql2_connection" do
    let(:client) { double(Mysql2::EM::Client) }

    context 'when fibered_mysql2 adapter is used' do
      subject { ActiveRecord::Base.connection }

      before do
        expect(Mysql2::EM::Client).to receive(:new).and_return(client)
        allow(client).to receive(:query_options) { {} }
        allow(client).to receive(:server_info).and_return({ version: "5.7.27" })
        allow(client).to receive(:ping) { true }
        allow(client).to receive(:closed?) { false }
        allow(client).to receive(:query).and_return(stub_mysql_client_result)
        ActiveRecord::Base.establish_connection(
          :adapter => 'fibered_mysql2',
          :database => 'widgets',
          :username => 'root',
          :pool => 10
        )
        # Rails 7.2 adapters connect on first use rather than at checkout.
        if ActiveRecord.gem_version >= "7.2"
          allow(client).to receive(:abandon_results!)
          ActiveRecord::Base.connection.verify!
        end
      end

      it { is_expected.to be_a(FiberedMysql2::FiberedMysql2Adapter) }
    end
  end

  describe "transactions" do
    let(:client) { double(Mysql2::EM::Client) }
    let(:logger) { Logger.new(STDOUT) }
    let(:options) { [] }
    let(:config) { {} }
    let(:connection) { FiberedMysql2::FiberedMysql2Adapter.new(client, logger, options, config) }

    before do
      allow(client).to receive(:query_options) { {} }
      allow(client).to receive(:escape) { |query| query }
      allow(client).to receive(:ping) { true }
      allow(client).to receive(:close)
      allow(client).to receive(:closed?) { false }
      allow(client).to receive(:server_info).and_return({ version: "5.7.27" })
      allow(client).to receive(:query).and_return(stub_mysql_client_result)
      # Rails 7.2 abandons any pending results after every query.
      allow(client).to receive(:abandon_results!) if ActiveRecord.gem_version >= "7.2"
      # Rails 8.0 reads the affected row count after every query.
      allow(client).to receive(:affected_rows) { 0 } if ActiveRecord.gem_version >= "8.0"
    end

    it "should work with basic nesting" do
      expect(client).to receive(:query).with("BEGIN").and_return(stub_mysql_client_result)
      expect(client).to receive(:query).with("show tables").and_return(stub_mysql_client_result)
      expect(client).to receive(:query).with("COMMIT").and_return(stub_mysql_client_result)

      connection.transaction do
        connection.exec_query("show tables")
      end
    end

    if Rails::VERSION::MAJOR >= 6
      context "with an empty transaction" do
        context "with lazy transactions disabled" do
          before { connection.disable_lazy_transactions! }

          it "starts and commits a transaction even without any queries" do
            expect(client).to receive(:query).with("BEGIN").and_return(stub_mysql_client_result)
            expect(client).to receive(:query).with("COMMIT").and_return(stub_mysql_client_result)

            connection.transaction do
              expect(connection.current_transaction.materialized?).to be_truthy
            end
          end
        end

        context "with lazy transactions enabled" do
          before { connection.enable_lazy_transactions! }

          it 'does not materialize a transaction without any queries' do
            transaction = nil
            connection.transaction do
              transaction = connection.current_transaction
              expect(transaction.materialized?).to be_falsey
            end
            expect(transaction.materialized?).to be_falsey
          end

          it 'materializes a transaction when the first query is performed' do
            expect(client).to receive(:query).with("BEGIN").and_return(stub_mysql_client_result)
            expect(client).to receive(:query).with("show tables").and_return(stub_mysql_client_result)
            expect(client).to receive(:query).with("COMMIT").and_return(stub_mysql_client_result)

            connection.transaction do
              expect(connection.current_transaction.materialized?).to be_falsey
              connection.exec_query("show tables")
              expect(connection.current_transaction.materialized?).to be_truthy
            end
          end
        end
      end
    end
  end
end
