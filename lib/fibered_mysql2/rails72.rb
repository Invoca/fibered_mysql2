# frozen_string_literal: true

# Loaded only on Rails 7.2+, so the code paths for earlier Rails versions stay exactly as they are.

module FiberedMysql2
  module Rails72
    module ConnectionPool
      # Rails 7.2 tracks leases instead of @thread_cached_conns, so orphaned connections are found among the pool's own.
      def reap_connections
        @connections.select { |connection| connection.in_use? && !connection.owner.alive? }.each { |connection| checkin(connection) }
      end
    end
  end
end

# Rails 7.2 already leases connections per ActiveSupport::IsolatedExecutionState.context (the Fiber here).
FiberedMysql2::FiberedDatabaseConnectionPool.remove_method(:connection)
ActiveRecord::ConnectionAdapters::ConnectionPool.prepend(FiberedMysql2::Rails72::ConnectionPool)

# Rails 7.2 resolves adapters through this registry instead of `<adapter>_connection` factory methods.
ActiveRecord::ConnectionAdapters.register("fibered_mysql2", "FiberedMysql2::FiberedMysql2Adapter", "active_record/connection_adapters/fibered_mysql2_adapter")
