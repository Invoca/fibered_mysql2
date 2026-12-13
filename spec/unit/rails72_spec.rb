# frozen_string_literal: true

RSpec.describe "Rails 7.2 overrides" do
  if ActiveRecord.gem_version < "7.2"
    context "before Rails 7.2" do
      it "loads none of them" do
        expect(defined?(FiberedMysql2::Rails72)).to be_nil
      end

      it "keeps the per-fiber connection cache" do
        expect(FiberedMysql2::FiberedDatabaseConnectionPool.instance_method(:connection).owner).to eq(FiberedMysql2::FiberedDatabaseConnectionPool)
        expect(ActiveRecord::ConnectionAdapters::ConnectionPool.instance_method(:reap_connections).owner).to eq(FiberedMysql2::FiberedDatabaseConnectionPool)
      end

      it "creates connections through the fibered_mysql2_connection factory" do
        expect(ActiveRecord::Base.singleton_class.ancestors).to include(FiberedMysql2::FiberedMysql2ConnectionFactory)
      end
    end
  else
    context "on Rails 7.2" do
      it "leaves connection to Rails' own fiber-aware leases" do
        expect(FiberedMysql2::FiberedDatabaseConnectionPool.method_defined?(:connection, false)).to be(false)
      end

      it "reaps orphaned connections among the pool's own" do
        expect(ActiveRecord::ConnectionAdapters::ConnectionPool.instance_method(:reap_connections).owner).to eq(FiberedMysql2::Rails72::ConnectionPool)
      end

      it "registers the adapter with the Rails adapter registry" do
        expect(ActiveRecord::ConnectionAdapters.resolve("fibered_mysql2")).to eq(FiberedMysql2::FiberedMysql2Adapter)
      end
    end
  end
end
