#!/usr/bin/env bash
set -euo pipefail

cd "${GITHUB_WORKSPACE:?}/etendo_core"
MODULE="modules/com.etendoerp.db.extended"
LOGIN_URL="http://localhost:8080/${CONTEXT_NAME:-etendo}/security/Login_FS.html"
export PGPASSWORD="${BBDD_PASSWORD:?}"
PSQL=(psql -v ON_ERROR_STOP=1 -h localhost -U "${BBDD_USER:?}" -d "${BBDD_SID:?}")

config_row() {
  "${PSQL[@]}" <<EOF
INSERT INTO etarc_table_config (
  etarc_table_config_id, ad_client_id, ad_org_id, isactive,
  created, createdby, updated, updatedby, ad_table_id, ad_column_id
) VALUES (
  '$1', '0', '0', 'Y', now(), '$2', now(), '$2', '$3', '$4'
);
EOF
}

regression() {
  config_row abcdefabcdefabcdefabcdefabcdefab 0 A1E2D02EE8154BD59FA6747C9E85A928 F038FDD2AAEC47AAA752573384DF5DCB
  "${PSQL[@]}" -c "SELECT * FROM etarc_table_config WHERE etarc_table_config_id = 'abcdefabcdefabcdefabcdefabcdefab';"
  "${PSQL[@]}" -c "DELETE FROM etarc_table_config WHERE etarc_table_config_id = 'abcdefabcdefabcdefabcdefabcdefab';"
}

tomcat_check() {
  "$CATALINA_HOME/bin/catalina.sh" start
  sleep 60
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' "$LOGIN_URL" || true)"
  "$CATALINA_HOME/bin/catalina.sh" stop || true
  if [ "$code" != "200" ]; then
    echo "::error::Tomcat failed $1. Response code: $code"
    exit 1
  fi
  echo "Tomcat OK $1"
}

timed_update() {
  local start=$SECONDS
  ./gradlew update.database -Dforce=yes smartbuild
  echo "$1=$((SECONDS - start))" >> "$GITHUB_STEP_SUMMARY"
}

echo "::group::Partition config"
config_row 0783EE16357C471B8D6DC5BD3F126364 100 F6C3CA3DB2464E80AF5A05BEAFCCAED0 768FB9C188ED43F18D49E4E4873674C9
python3 -m venv "$MODULE/.venv"
"$MODULE/.venv/bin/pip" install -q pyyaml psycopg2-binary
echo yes | "$MODULE/.venv/bin/python" "$MODULE/tool/migrate.py"
echo "::endgroup::"

echo "::group::update.database (partitioned)"
echo '### Partitioning (seconds, update.database + smartbuild)' >> "$GITHUB_STEP_SUMMARY"
timed_update "- partitioned"
echo "::endgroup::"

echo "::group::Regression on partitioned table"
regression
echo "::endgroup::"

echo "::group::export.database must refuse partitioned tables"
"${PSQL[@]}" -c "UPDATE ad_module SET isindevelopment = 'Y', name = 'ChangeToExport' WHERE ad_module_id = '502453E6AD584DF4A0527C156FA0E800';"
set +e
./gradlew export.database --info > export_output.log 2>&1
code=$?
set -e
if [ "$code" = "0" ]; then
  echo "::error::export.database should have failed, but it exited with code 0."
  exit 1
fi
if ! grep -q "ERROR: The module contains partitioned" export_output.log; then
  cat export_output.log
  echo "::error::export.database did not return the expected error about partitioned tables."
  exit 1
fi
echo "export.database correctly failed due to partitioned tables in a development module"
"${PSQL[@]}" -c "UPDATE ad_module SET isindevelopment = 'N' WHERE ad_module_id = '502453E6AD584DF4A0527C156FA0E800';"
echo "::endgroup::"

tomcat_check "after partitioning"

echo "::group::Unpartition"
echo yes | "$MODULE/.venv/bin/python" "$MODULE/tool/unpartition.py" "etarc_table_config"
timed_update "- unpartitioned"
echo "::endgroup::"

echo "::group::Regression after unpartition"
regression
echo "::endgroup::"

tomcat_check "after unpartitioning"
