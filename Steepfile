# frozen_string_literal: true

D = Steep::Diagnostic

target :lib do
  signature "sig"

  check "lib"

  library "fileutils"
  library "json"
  library "digest"
  library "net-http"

  configure_code_diagnostics(D::Ruby.lenient)
end
