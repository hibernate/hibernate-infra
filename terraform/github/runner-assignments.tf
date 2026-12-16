locals {
  ubuntu     = "ubuntu-latest"
  windows    = "windows-latest"
  commonhaus = "runs-on/fleet=linux-standard/env=commonhaus"
  ibm        = "runs-on/fleet=linux-standard/env=ibm"

  runner_assignments = {
    RUNNER_BENCHMARK       = local.ubuntu
    RUNNER_CHECKS          = local.ibm
    RUNNER_DB_COCKROACHDB  = local.ubuntu
    RUNNER_DB_DB2          = local.ibm
    RUNNER_DB_EDB          = local.ibm
    RUNNER_DB_H2           = local.ubuntu
    RUNNER_DB_HSQLDB       = local.ubuntu
    RUNNER_DB_INFORMIX     = local.ibm
    RUNNER_DB_MARIADB      = local.ubuntu
    RUNNER_DB_MILVUS       = local.ibm
    RUNNER_DB_MSSQL        = local.ibm
    RUNNER_DB_MYSQL        = local.ubuntu
    RUNNER_DB_NEO4J        = local.ibm
    RUNNER_DB_ORACLE       = local.ibm
    RUNNER_DB_POSTGRESQL   = local.ubuntu
    RUNNER_DB_SPANNER      = local.commonhaus
    RUNNER_DB_SPANNERPGSQL = local.commonhaus
    RUNNER_DB_SYBASE       = local.ibm
    RUNNER_DB_TIDB         = local.ibm
    RUNNER_ECLIPSE         = local.ubuntu
    RUNNER_ELASTICSEARCH   = local.ubuntu
    RUNNER_INITIAL         = local.ibm
    RUNNER_JDK             = local.commonhaus
    RUNNER_MISC            = local.ubuntu
    RUNNER_OPENSEARCH      = local.commonhaus
    RUNNER_TCK             = local.ibm
    RUNNER_WINDOWS         = local.windows
  }
}
