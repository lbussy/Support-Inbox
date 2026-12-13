#include "support_bundle_private_artifact.hpp"
#include "json.hpp"
#include <fstream>
#include <iostream>

int main(int argc, char** argv) {
    if (argc != 3) return 1;
    std::ifstream input(argv[1]);
    nlohmann::json j;
    input >> j;
    SupportBundleReceipt r;
    r.case_id = j.at("case_id").get<std::string>();
    r.artifact_id = j.at("artifact_id").get<std::string>();
    r.created_at_utc = j.at("created_at_utc").get<std::string>();
    r.archive_filename = j.at("archive_filename").get<std::string>();
    r.archive_size = j.at("archive_size").get<std::uint64_t>();
    r.archive_sha256 = j.at("archive_sha256").get<std::string>();
    r.encrypted_filename = j.at("encrypted_filename").get<std::string>();
    r.encrypted_size = j.at("encrypted_size").get<std::uint64_t>();
    r.encrypted_sha256 = j.at("encrypted_sha256").get<std::string>();
    r.bundle_encryption_key_id = j.at("bundle_encryption_key_id").get<std::string>();
    if (!j.at("issue_url").is_null()) r.issue_url = j.at("issue_url").get<std::string>();
    auto result = write_support_bundle_receipt(argv[2], r);
    if (!result.written()) return 2;
    std::cout << std::ifstream(result.path).rdbuf();
}
