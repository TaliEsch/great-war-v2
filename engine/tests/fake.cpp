#include <windows.h>

#include <array>
#include <string_view>

#include "bridge_spec.hpp"
#include "carryover_spec.hpp"
#include "maps.hpp"
#include "marker.hpp"
#include "spec.hpp"
#include "step.hpp"
#include "tests/fake_ai_hooks.hpp"
#include "tests/fake_client_hg.hpp"
#include "tests/fake_client_scars.hpp"
#include "tests/fake_step1.hpp"
#include "tests/fake_step3.hpp"
#include "tests/fake_step4.hpp"

namespace {
using tgwv2::marker::parse;
using tgwv2::marker::parse_config;
constexpr auto kVersion = LR"(Z:\app\version.dll)";
static_assert(tgwv2::version_path(LR"(Z:\app\VERSION.dll)", kVersion));
static_assert(tgwv2::version_path(LR"(Z:\app\VERSION.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\APP\VERSION.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\app\VERSI~1.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\app\VERSION.DLL.)", kVersion));
constexpr std::string_view kGood = "enable=1\nstep=0\nrun_id=P104a\nlog_dir=Z:\\a.b_1-\\play-evidence\\P104a\\loader\n";
constexpr std::string_view kStep1 = "enable=1\nstep=1\nrun_id=P105\nlog_dir=Z:\\a.b_1-\\play-evidence\\P105\\loader\n";
constexpr std::string_view kStep2 = "enable=1\nstep=2\nrun_id=P106\nlog_dir=Z:\\a.b_1-\\play-evidence\\P106\\loader\n";
constexpr std::string_view kStep3 = "enable=1\nstep=3\nrun_id=P107\nlog_dir=Z:\\a.b_1-\\play-evidence\\P107\\loader\n";
constexpr std::string_view kStep4 = "enable=1\nstep=4\nrun_id=P108\nlog_dir=Z:\\a.b_1-\\play-evidence\\P108\\loader\n";
static_assert(!parse(kGood).empty());
static_assert(parse_config(kStep1).step == 1UL && !parse_config(kStep1).log_dir.empty());
static_assert(parse_config(kStep2).step == 2UL && !parse_config(kStep2).log_dir.empty());
static_assert(parse_config(kStep3).step == 3UL && !parse_config(kStep3).log_dir.empty());
static_assert(parse_config(kStep4).step == 4UL && !parse_config(kStep4).log_dir.empty());
static_assert(
    parse_config("enable=1\nstep=5\nrun_id=P108\nlog_dir=Z:\\x\\play-evidence\\P108\\loader\n").log_dir.empty());
static_assert(parse(kGood.substr(1)).empty());
static_assert(parse(kGood.substr(0, kGood.size() - 1)).empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\x\\play-evidence\\P104a\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\..\\play-evidence\\P104\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\x\\play-evidence\\P104\\loader\nhooks=1\n").empty());
constexpr bool negatives() {
    constexpr std::array kNames = {
        ".", "..", "a.", "con.in", "COM1", "nUL", "c:", "a/b", "x y", "", "a\\b", "a:b", "a\t", "\x81",
    };
    constexpr std::array kIds = {"P", "p1", "P0", "P01", "P1a2", "P1A", "P1aa", "Pa", "P12-"};
    return std::ranges::none_of(kNames, tgwv2::marker::component) &&
           std::ranges::none_of(kIds, tgwv2::marker::valid_id);
}
static_assert(negatives());
constexpr bool length_check() {
    constexpr std::string_view kEnd = R"(\play-evidence\P1\loader)";
    std::array<char, MAX_PATH> text{};
    text.fill('x');
    std::ranges::copy(std::string_view("Z:\\"), text.begin());
    for (const std::size_t length : {231U, 232U}) {
        std::ranges::copy(kEnd, text.begin() + static_cast<std::ptrdiff_t>(length - kEnd.size()));
        if (tgwv2::marker::route({text.data(), length}, "P1") != (length == 231U)) {
            return false;
        }
    }
    return true;
}
static_assert(length_check());
constexpr bool spec_check() {
    constexpr std::string_view kGoodSpec =
        "schema=1\nbuild=17044257\npatch_len=5\nprologue=00112233445566778899aabbccddeeff\n"
        "image_size=0x10000\nhook_rva=0x1000\ncall_preview_rva=0x1100\ncall_bind_rva=0x1200\n"
        "call_reverse_rva=0x1300\ncall_launch_rva=0x1400\ncall_autoresolve_rva=0x0\n"
        "obj_mgr_ptr_rva=0x2000\nobj_mgr_find_slot=0x10\ncomp_id_ptr_rva=0x2010\nregion_map_rva=0x2020\n"
        "region_vt_rva=0x2030\nregion_vt2_rva=0x2040\ninst_vt_rva=0x2050\ninst_base_vt_rva=0x2060\n"
        "off_go_type=0x8\noff_go_comps=0x10\noff_type_slots=0x8\n"
        "off_reg_size=0x60\noff_reg_type=0x8\noff_reg_owner=0x10\noff_reg_stars=0x14\noff_reg_max_stars=0x18\n"
        "off_reg_front_ages=0x20\noff_reg_battle_counts=0x38\noff_reg_vt2=0x50\n"
        "off_rtype_id=0x8\noff_rtype_fronts=0x10\noff_front_stride=0x10\n"
        "off_map_is_nil=0x19\noff_map_key=0x1c\noff_map_val=0x20\n"
        "off_inst_size=0x60\noff_inst_name=0x8\noff_inst_crc=0x28\noff_inst_strategic=0x30\n";
    constexpr std::string_view kGoodSpec2 =
        "schema=2\nbuild=17044257\npatch_len=5\nprologue=00112233445566778899aabbccddeeff\n"
        "find_inst_prologue=ffeeddccbbaa99887766554433221100\n"
        "image_size=0x10000\nhook_rva=0x1000\ncall_preview_rva=0x1100\ncall_bind_rva=0x1200\n"
        "call_reverse_rva=0x1300\ncall_launch_rva=0x1400\ncall_autoresolve_rva=0x0\n"
        "obj_mgr_ptr_rva=0x2000\nobj_mgr_find_slot=0x10\ncomp_id_ptr_rva=0x2010\nregion_map_rva=0x2020\n"
        "region_vt_rva=0x2030\nregion_vt2_rva=0x2040\ninst_vt_rva=0x2050\ninst_base_vt_rva=0x2060\n"
        "off_go_type=0x8\noff_go_comps=0x10\noff_type_slots=0x8\n"
        "off_reg_size=0x60\noff_reg_type=0x8\noff_reg_owner=0x10\noff_reg_stars=0x14\noff_reg_max_stars=0x18\n"
        "off_reg_front_ages=0x20\noff_reg_battle_counts=0x38\noff_reg_vt2=0x50\n"
        "off_rtype_id=0x8\noff_rtype_fronts=0x10\noff_front_stride=0x10\n"
        "off_map_is_nil=0x19\noff_map_key=0x1c\noff_map_val=0x20\n"
        "off_inst_size=0x60\noff_inst_name=0x8\noff_inst_crc=0x28\noff_inst_strategic=0x30\n"
        "find_inst_rva=0x1700\ninst_mgr_rva=0x2100\ninst_mgr_vt_rva=0x2200\n"
        "off_mgr_size=0x40\noff_mgr_head=0x10\noff_mgr_count=0x18\n";
    tgwv2::spec::Step1Spec parsed{};
    if (!tgwv2::spec::parse(kGoodSpec, parsed) || parsed.prologue_len != 16UL || parsed.patch_len != 5UL) {
        return false;
    }
    if (!tgwv2::spec::parse_step2(kGoodSpec2, parsed) || parsed.schema != 2UL ||
        parsed.find_inst_prologue_len != 16UL) {
        return false;
    }
    return !tgwv2::spec::parse(kGoodSpec2, parsed) && !tgwv2::spec::parse_step2(kGoodSpec, parsed) &&
           !tgwv2::spec::parse(kGoodSpec.substr(1), parsed) &&
           !tgwv2::spec::parse(kGoodSpec.substr(0, kGoodSpec.size() - 1U), parsed);
}
static_assert(spec_check());
constexpr bool maps_check() {
    constexpr std::string_view kGoodMaps = "schema=1\n# Lua table\nregion,depth,faction,instance_name,marker\n"
                                           "20,2,ALLIED,synth_map_deep_1918,-1\n20,2,ANY,SYNTH_FALLBACK,0\n";
    tgwv2::maps::MapTable tbl{};
    if (tgwv2::maps::parse(kGoodMaps, tbl) != tgwv2::maps::TableErr::kNone || tbl.count != 2U) {
        return false;
    }
    const auto* exact =
        tgwv2::maps::lookup(tbl, {.region = 20, .depth = 2, .faction = tgwv2::maps::FactionKey::kAllied});
    const auto* any = tgwv2::maps::lookup(tbl, {.region = 20, .depth = 2, .faction = tgwv2::maps::FactionKey::kGerman});
    const auto* d1 = tgwv2::maps::lookup(tbl, {.region = 20, .depth = 1, .faction = tgwv2::maps::FactionKey::kAllied});
    if (exact == nullptr || std::string_view(exact->name.data(), exact->name_len) != "SYNTH_MAP_DEEP_1918" ||
        exact->marker != -1 || any == nullptr ||
        std::string_view(any->name.data(), any->name_len) != "SYNTH_FALLBACK" || any->marker != 0 || d1 != nullptr) {
        return false;
    }
    constexpr std::string_view kDepth1 = "schema=1\nregion,depth,faction,instance_name,marker\n19,1,GERMAN,MAP_D1,-1\n";
    if (tgwv2::maps::parse(kDepth1, tbl) != tgwv2::maps::TableErr::kNone || tbl.count != 1U) {
        return false;
    }
    const auto* d1_hit =
        tgwv2::maps::lookup(tbl, {.region = 19, .depth = 1, .faction = tgwv2::maps::FactionKey::kGerman});
    const auto* d1_miss =
        tgwv2::maps::lookup(tbl, {.region = 19, .depth = 1, .faction = tgwv2::maps::FactionKey::kAllied});
    if (d1_hit == nullptr || std::string_view(d1_hit->name.data(), d1_hit->name_len) != "MAP_D1" ||
        d1_hit->marker != -1 || d1_miss != nullptr) {
        return false;
    }
    constexpr std::string_view kDepth0 = "schema=1\nregion,depth,faction,instance_name,marker\n20,0,ALLIED,MAP_A,-1\n";
    constexpr std::string_view kDepth17 =
        "schema=1\nregion,depth,faction,instance_name,marker\n20,17,ALLIED,MAP_A,-1\n";
    constexpr std::string_view kDup =
        "schema=1\nregion,depth,faction,instance_name,marker\n20,2,ALLIED,MAP_A,-1\n20,2,ALLIED,MAP_B,-1\n";
    constexpr std::string_view kEmpty = "schema=1\nregion,depth,faction,instance_name,marker\n";
    return tgwv2::maps::parse(kDepth0, tbl) == tgwv2::maps::TableErr::kDepth &&
           tgwv2::maps::parse(kDepth17, tbl) == tgwv2::maps::TableErr::kDepth &&
           tgwv2::maps::parse(kDup, tbl) == tgwv2::maps::TableErr::kDuplicate &&
           tgwv2::maps::parse(kEmpty, tbl) == tgwv2::maps::TableErr::kEmpty;
}
static_assert(maps_check());
constexpr bool maps_schema2_match(const tgwv2::maps::MapTable& tbl, tgwv2::maps::LookupKey key,
                                  std::string_view expected) {
    const auto* hit = tgwv2::maps::lookup(tbl, key);
    return hit != nullptr && std::string_view(hit->name.data(), hit->name_len) == expected;
}
constexpr bool maps_schema2_lookup_check() {
    constexpr std::string_view kSchema2 = "schema=2\n# Bounded score selector\n"
                                          "region,depth,faction,instance_name,marker,weight,min_score,max_score\n"
                                          "20,2,ALLIED,MAP_LEGACY,-1,0,0,0\n"
                                          "32,1,ANY,MAP_1914,-1,11,0,11\n"
                                          "32,1,ANY,MAP_1916,-1,11,12,36\n"
                                          "32,1,ANY,MAP_1918,-1,11,37,2147483647\n"
                                          "19,2,GERMAN,MAP_EXACT,-1,5,10,20\n"
                                          "19,2,ANY,MAP_ANY_FALLBACK,-1,0,0,0\n";
    tgwv2::maps::MapTable tbl{};
    if (tgwv2::maps::parse(kSchema2, tbl) != tgwv2::maps::TableErr::kNone || tbl.count != 6U) {
        return false;
    }
    using F = tgwv2::maps::FactionKey;
    const bool legacy_ok = maps_schema2_match(
        tbl, {.region = 20, .depth = 2, .faction = F::kAllied, .front_age = -1, .battle_count = -1}, "MAP_LEGACY");
    const bool bands_ok =
        maps_schema2_match(tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 0, .battle_count = 0},
                           "MAP_1914") &&
        maps_schema2_match(tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 11, .battle_count = 0},
                           "MAP_1914") &&
        maps_schema2_match(tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 1, .battle_count = 1},
                           "MAP_1916") &&
        maps_schema2_match(tbl, {.region = 32, .depth = 1, .faction = F::kGerman, .front_age = 14, .battle_count = 2},
                           "MAP_1916") &&
        maps_schema2_match(tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 15, .battle_count = 2},
                           "MAP_1918") &&
        maps_schema2_match(
            tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 2147483647, .battle_count = 0},
            "MAP_1918") &&
        tgwv2::maps::lookup(
            tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 2147483647, .battle_count = 1}) ==
            nullptr;
    const bool bad_read_pass =
        tgwv2::maps::lookup(
            tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = -1, .battle_count = 0}) == nullptr &&
        tgwv2::maps::lookup(
            tbl, {.region = 32, .depth = 1, .faction = F::kAllied, .front_age = 10, .battle_count = -1}) == nullptr;
    const bool exact_wins =
        maps_schema2_match(tbl, {.region = 19, .depth = 2, .faction = F::kGerman, .front_age = 10, .battle_count = 0},
                           "MAP_EXACT") &&
        tgwv2::maps::lookup(
            tbl, {.region = 19, .depth = 2, .faction = F::kGerman, .front_age = 5, .battle_count = 0}) == nullptr &&
        maps_schema2_match(tbl, {.region = 19, .depth = 2, .faction = F::kAllied, .front_age = -1, .battle_count = -1},
                           "MAP_ANY_FALLBACK");
    return legacy_ok && bands_ok && bad_read_pass && exact_wins;
}
constexpr bool maps_schema2_reject_check() {
    tgwv2::maps::MapTable tbl{};
    constexpr std::string_view kHdr =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n";
    constexpr std::string_view kOverlap =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,11,0,12\n32,1,ANY,MAP_B,-1,11,12,36\n";
    constexpr std::string_view kMixWild =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,0,0,0\n32,1,ANY,MAP_B,-1,11,0,11\n";
    constexpr std::string_view kWeightMismatch =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,11,0,11\n32,1,ANY,MAP_B,-1,10,12,36\n";
    constexpr std::string_view kZeroWtBound =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,0,0,11\n";
    constexpr std::string_view kInverted =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,11,20,10\n";
    constexpr std::string_view kOverflow =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "32,1,ANY,MAP_A,-1,11,0,2147483648\n";
    return tgwv2::maps::parse(kHdr, tbl) == tgwv2::maps::TableErr::kEmpty &&
           tgwv2::maps::parse(kOverlap, tbl) == tgwv2::maps::TableErr::kDuplicate &&
           tgwv2::maps::parse(kMixWild, tbl) == tgwv2::maps::TableErr::kDuplicate &&
           tgwv2::maps::parse(kWeightMismatch, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kZeroWtBound, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kInverted, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kOverflow, tbl) == tgwv2::maps::TableErr::kRow;
}
constexpr bool maps_range_lookup_check() {
    constexpr std::string_view kTbl =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "#range=11,0,11,36\n#range=11,1,0,25\n#range=11,2,-1,14\n#range=11,3,-1,3\n#range=11,4,-1,-1\n"
        "#range=13,0,5,10\n"
        "1,1,ALLIED,M_LATE,0,11,37,2147483647\n"
        "1,1,ALLIED,M_EARLY,0,11,0,11\n"
        "1,1,ALLIED,M_MID,0,11,12,36\n"
        "2,1,ALLIED,C_EARLY,0,13,0,11\n"
        "2,1,ALLIED,C_MID,0,13,12,36\n"
        "2,1,ALLIED,C_LATE,0,13,37,2147483647\n"
        "3,1,ALLIED,N_EARLY,0,11,0,10\n"
        "3,1,ALLIED,N_MID,0,11,15,36\n"
        "3,1,ALLIED,N_LATE,0,11,37,2147483647\n"
        "4,1,ALLIED,U_EARLY,0,7,0,11\n"
        "4,1,ALLIED,U_MID,0,7,12,36\n"
        "4,1,ALLIED,U_LATE,0,7,37,2147483647\n";
    tgwv2::maps::MapTable tbl{};
    if (tgwv2::maps::parse(kTbl, tbl) != tgwv2::maps::TableErr::kNone || tbl.range_count != 6U) {
        return false;
    }
    using F = tgwv2::maps::FactionKey;
    const bool std_ok =
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 11, .battle_count = 0},
                           "M_EARLY") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 12, .battle_count = 0},
                           "M_MID") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 0, .battle_count = 1},
                           "M_EARLY") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 1, .battle_count = 1},
                           "M_MID") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 14, .battle_count = 2},
                           "M_MID") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 15, .battle_count = 2},
                           "M_LATE") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 3, .battle_count = 3},
                           "M_MID") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 4, .battle_count = 3},
                           "M_LATE") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 0, .battle_count = 4},
                           "M_LATE") &&
        maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 0, .battle_count = 9},
                           "M_LATE");
    const bool arbitrary_ok =
        maps_schema2_match(tbl, {.region = 2, .depth = 1, .faction = F::kAllied, .front_age = 6, .battle_count = 0},
                           "C_MID") &&
        maps_schema2_match(tbl, {.region = 2, .depth = 1, .faction = F::kAllied, .front_age = 11, .battle_count = 0},
                           "C_LATE") &&
        maps_schema2_match(tbl, {.region = 2, .depth = 1, .faction = F::kAllied, .front_age = 1, .battle_count = 1},
                           "C_MID");
    const bool fallback_ok =
        tgwv2::maps::lookup(
            tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = -1, .battle_count = 0}) == nullptr &&
        tgwv2::maps::lookup(
            tbl, {.region = 1, .depth = 1, .faction = F::kAllied, .front_age = 0, .battle_count = 200000000}) ==
            nullptr &&
        tgwv2::maps::lookup(
            tbl, {.region = 3, .depth = 1, .faction = F::kAllied, .front_age = 12, .battle_count = 0}) == nullptr &&
        maps_schema2_match(tbl, {.region = 4, .depth = 1, .faction = F::kAllied, .front_age = 5, .battle_count = 1},
                           "U_MID");
    return std_ok && arbitrary_ok && fallback_ok;
}
constexpr bool maps_range_reject_check() {
    tgwv2::maps::MapTable tbl{};
    constexpr std::string_view kSchema1 =
        "schema=1\nregion,depth,faction,instance_name,marker\n#range=11,0,11,36\n1,1,ALLIED,M_A,-1\n";
    constexpr std::string_view kBeforeCols =
        "schema=2\n#range=11,0,11,36\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "1,1,ALLIED,M_A,-1,0,0,0\n";
    constexpr std::string_view kAfterRow =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "1,1,ALLIED,M_A,-1,0,0,0\n#range=11,0,11,36\n";
    constexpr std::string_view kDup = "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
                                      "#range=11,0,11,36\n#range=11,0,10,30\n1,1,ALLIED,M_A,-1,0,0,0\n";
    constexpr std::string_view kInverted =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "#range=11,0,20,10\n1,1,ALLIED,M_A,-1,0,0,0\n";
    constexpr std::string_view kZeroWeight =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n"
        "#range=0,0,11,36\n1,1,ALLIED,M_A,-1,0,0,0\n";
    return tgwv2::maps::parse(kSchema1, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kBeforeCols, tbl) == tgwv2::maps::TableErr::kHeader &&
           tgwv2::maps::parse(kAfterRow, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kDup, tbl) == tgwv2::maps::TableErr::kDuplicate &&
           tgwv2::maps::parse(kInverted, tbl) == tgwv2::maps::TableErr::kRow &&
           tgwv2::maps::parse(kZeroWeight, tbl) == tgwv2::maps::TableErr::kRow;
}
static_assert(maps_schema2_lookup_check());
static_assert(maps_schema2_reject_check());
static_assert(maps_range_lookup_check());
static_assert(maps_range_reject_check());
static_assert(tgwv2::maps::kMaxMapEntries == 640U);
static_assert(tgwv2::maps::kMaxRangeRules == 64U);
static_assert(tgwv2::maps::kMaxMapsBytes == 65536U);
static_assert(tgwv2::kMaxRecreateRules == 640U);

struct MapsBuf {
    std::array<char, tgwv2::maps::kMaxMapsBytes + 128U> data{};
    std::size_t len = 0U;
};

bool maps_buf_push_sv(MapsBuf& buf, std::string_view sv) {
    if (buf.len + sv.size() > buf.data.size()) {
        return false;
    }
    std::memcpy(buf.data.data() + buf.len, sv.data(), sv.size());
    buf.len += sv.size();
    return true;
}

bool maps_buf_push_uint(MapsBuf& buf, std::size_t v) {
    if (v == 0U) {
        return maps_buf_push_sv(buf, "0");
    }
    std::array<char, 16> tmp{};
    std::size_t n = 0U;
    while (v != 0U && n < tmp.size()) {
        tmp[n] = static_cast<char>('0' + (v % 10U));
        n += 1U;
        v /= 10U;
    }
    while (n > 0U) {
        n -= 1U;
        if (!maps_buf_push_sv(buf, {&tmp[n], 1U})) {
            return false;
        }
    }
    return true;
}

bool maps_buf_push_row(MapsBuf& buf, std::size_t idx) {
    const std::size_t reg = 1U + (idx >> 4U);
    const std::size_t dep = 1U + (idx & 15U);
    return maps_buf_push_uint(buf, reg) && maps_buf_push_sv(buf, ",") && maps_buf_push_uint(buf, dep) &&
           maps_buf_push_sv(buf, ",ALLIED,M_") && maps_buf_push_uint(buf, reg) && maps_buf_push_sv(buf, "_") &&
           maps_buf_push_uint(buf, dep) && maps_buf_push_sv(buf, ",-1\n");
}

std::string_view maps_buf_view(const MapsBuf& buf) {
    return {buf.data.data(), buf.len};
}

bool build_padded_maps(MapsBuf& buf, std::size_t target_len) {
    constexpr std::string_view kHdr = "schema=1\nregion,depth,faction,instance_name,marker\n#";
    constexpr std::string_view kRow = "\n1,1,ALLIED,M_CAP,-1\n";
    buf.len = 0U;
    if (!maps_buf_push_sv(buf, kHdr)) {
        return false;
    }
    while (buf.len + kRow.size() < target_len) {
        if (!maps_buf_push_sv(buf, "x")) {
            return false;
        }
    }
    return maps_buf_push_sv(buf, kRow) && buf.len == target_len;
}

bool build_range_limit_maps(MapsBuf& buf, std::size_t rule_count) {
    constexpr std::string_view kHdr =
        "schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n";
    buf.len = 0U;
    if (!maps_buf_push_sv(buf, kHdr)) {
        return false;
    }
    for (std::size_t i = 0U; i < rule_count; ++i) {
        if (!maps_buf_push_sv(buf, "#range=11,") || !maps_buf_push_uint(buf, i) || !maps_buf_push_sv(buf, ",-1,-1\n")) {
            return false;
        }
    }
    return maps_buf_push_sv(buf, "1,1,ALLIED,M_R,-1,0,0,0\n");
}

bool verify_maps_limits() {
    static tgwv2::maps::MapTable tbl{};
    static MapsBuf buf{};
    constexpr std::string_view kHdr = "schema=1\nregion,depth,faction,instance_name,marker\n";
    buf.len = 0U;
    if (!maps_buf_push_sv(buf, kHdr)) {
        return false;
    }
    for (std::size_t i = 0U; i < tgwv2::maps::kMaxMapEntries; ++i) {
        if (!maps_buf_push_row(buf, i)) {
            return false;
        }
    }
    using F = tgwv2::maps::FactionKey;
    const bool full_ok = tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kNone &&
                         tbl.count == tgwv2::maps::kMaxMapEntries &&
                         maps_schema2_match(tbl, {.region = 1, .depth = 1, .faction = F::kAllied}, "M_1_1") &&
                         maps_schema2_match(tbl, {.region = 40, .depth = 16, .faction = F::kAllied}, "M_40_16");
    const bool over_ok = full_ok && maps_buf_push_row(buf, tgwv2::maps::kMaxMapEntries) &&
                         tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kOverflow;
    const bool cap_ok = over_ok && build_padded_maps(buf, tgwv2::maps::kMaxMapsBytes - 1U) &&
                        tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kNone && tbl.count == 1U;
    const bool range_cap_ok = cap_ok && build_padded_maps(buf, tgwv2::maps::kMaxMapsBytes) &&
                              tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kHeader &&
                              build_range_limit_maps(buf, tgwv2::maps::kMaxRangeRules) &&
                              tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kNone &&
                              tbl.range_count == tgwv2::maps::kMaxRangeRules;
    return range_cap_ok && build_range_limit_maps(buf, tgwv2::maps::kMaxRangeRules + 1U) &&
           tgwv2::maps::parse(maps_buf_view(buf), tbl) == tgwv2::maps::TableErr::kOverflow;
}
constexpr bool bridge_spec_check() {
    constexpr std::string_view kGoodBridge =
        "schema=3\nbuild=17044257\nimage_size=0x10000\nlog_only=1\n"
        "off_managed_script=0x10\noff_script_state=0x20\n"
        "call_global_rva=0x1000\ncall_global_patch_len=5\ncall_global_prologue=00112233445566778899aabbccddeeff\n"
        "lua_close_rva=0x1100\nlua_close_patch_len=5\nlua_close_prologue=ffeeddccbbaa99887766554433221100\n"
        "api_gettop=0x2000:0102030405060708090a0b0c\napi_settop=0x2020:0102030405060708090a0b0c\n"
        "api_pushvalue=0x2040:0102030405060708090a0b0c\napi_remove=0x2060:0102030405060708090a0b0c\n"
        "api_checkstack=0x2080:0102030405060708090a0b0c\napi_type=0x20a0:0102030405060708090a0b0c\n"
        "api_toboolean=0x20c0:0102030405060708090a0b0c\napi_tointeger=0x20e0:0102030405060708090a0b0c\n"
        "api_tonumber=0x2100:0102030405060708090a0b0c\napi_tolstring=0x2120:0102030405060708090a0b0c\n"
        "api_pushnil=0x2140:0102030405060708090a0b0c\napi_pushboolean=0x2160:0102030405060708090a0b0c\n"
        "api_pushinteger=0x2180:0102030405060708090a0b0c\napi_pushnumber=0x21a0:0102030405060708090a0b0c\n"
        "api_pushlstring=0x21c0:0102030405060708090a0b0c\napi_pushstring=0x21e0:0102030405060708090a0b0c\n"
        "api_pushcclosure=0x2200:0102030405060708090a0b0c\napi_pushlightuserdata=0x2220:0102030405060708090a0b0c\n"
        "api_createtable=0x2240:0102030405060708090a0b0c\napi_getfield=0x2260:0102030405060708090a0b0c\n"
        "api_setfield=0x2280:0102030405060708090a0b0c\napi_rawgeti=0x22a0:0102030405060708090a0b0c\n"
        "api_rawseti=0x22c0:0102030405060708090a0b0c\napi_getmetatable=0x22e0:0102030405060708090a0b0c\n"
        "api_setmetatable=0x2300:0102030405060708090a0b0c\napi_pcall=0x2320:0102030405060708090a0b0c\n"
        "api_next=0x2340:0102030405060708090a0b0c\napi_objlen=0x2360:0102030405060708090a0b0c\n";
    tgwv2::bridge_spec::BridgeSpec parsed{};
    if (!tgwv2::bridge_spec::parse(kGoodBridge, parsed) || parsed.schema != 3UL || parsed.log_only != 1UL ||
        parsed.call_global.patch_len != 5UL || parsed.apis[0].prologue_len != 12UL) {
        return false;
    }
    return !tgwv2::bridge_spec::parse(kGoodBridge.substr(1), parsed) &&
           !tgwv2::bridge_spec::parse(kGoodBridge.substr(0, kGoodBridge.size() - 1U), parsed);
}
static_assert(bridge_spec_check());
static_assert(tgwv2::ieee_crc32_upper("123456789") == 0xCBF43926U);

template <typename Fn> Fn get(HMODULE dll, const char* name) {
    auto* proc = reinterpret_cast<Fn>(GetProcAddress(dll, name));
    if (proc == nullptr) {
        ExitProcess(2);
    }
    return proc;
}
bool resource_a(HMODULE dll) {
    const auto size = get<decltype(&GetFileVersionInfoSizeA)>(dll, "GetFileVersionInfoSizeA");
    const auto extended = get<decltype(&GetFileVersionInfoSizeExA)>(dll, "GetFileVersionInfoSizeExA");
    std::array<char, MAX_PATH> file{};
    DWORD handle = 0;
    if (GetModuleFileNameA(nullptr, file.data(), MAX_PATH) == 0) {
        return false;
    }
    std::array<BYTE, 4096> data{};
    const DWORD len = size(file.data(), &handle);
    if (len == 0 || len > data.size() || extended(FILE_VER_GET_LOCALISED, file.data(), &handle) != len) {
        return false;
    }
    const auto read = get<decltype(&GetFileVersionInfoA)>(dll, "GetFileVersionInfoA");
    const auto read_ex = get<decltype(&GetFileVersionInfoExA)>(dll, "GetFileVersionInfoExA");
    const auto query = get<decltype(&VerQueryValueA)>(dll, "VerQueryValueA");
    LPVOID value = nullptr;
    UINT count = 0;
    return read(file.data(), handle, len, data.data()) != 0 &&
           read_ex(FILE_VER_GET_LOCALISED, file.data(), handle, len, data.data()) != 0 &&
           query(data.data(), "\\", &value, &count) != 0 && count == sizeof(VS_FIXEDFILEINFO) &&
           static_cast<VS_FIXEDFILEINFO*>(value)->dwFileVersionMS == 0x00010002;
}
bool resource_w(HMODULE dll) {
    auto size = get<decltype(&GetFileVersionInfoSizeW)>(dll, "GetFileVersionInfoSizeW");
    auto ex = get<decltype(&GetFileVersionInfoSizeExW)>(dll, "GetFileVersionInfoSizeExW");
    tgwv2::Path file{};
    if (!tgwv2::module_path(nullptr, file)) {
        return false;
    }
    DWORD id = 0;
    const DWORD length = ex(FILE_VER_GET_NEUTRAL, file.data(), &id);
    std::array<BYTE, 4096> data{};
    if (length == 0 || length > data.size() || size(file.data(), &id) != length) {
        return false;
    }
    const auto read = get<decltype(&GetFileVersionInfoW)>(dll, "GetFileVersionInfoW");
    const auto read_ex = get<decltype(&GetFileVersionInfoExW)>(dll, "GetFileVersionInfoExW");
    const auto query = get<decltype(&VerQueryValueW)>(dll, "VerQueryValueW");
    LPVOID info = nullptr;
    UINT bytes = 0;
    return read(file.data(), id, length, data.data()) != 0 &&
           read_ex(FILE_VER_GET_NEUTRAL, file.data(), id, length, data.data()) != 0 &&
           query(data.data(), L"\\", &info, &bytes) != 0 && bytes == sizeof(VS_FIXEDFILEINFO) &&
           static_cast<VS_FIXEDFILEINFO*>(info)->dwFileVersionLS == 0x00030004;
}

template <typename Char, typename Find, typename Install, typename Lang>
bool utilities(Find find, Install install, Lang lang, Char* kernel, std::array<Char, 13>& missing) {
    std::array<Char, MAX_PATH> current{};
    std::array<Char, MAX_PATH> dest{};
    UINT n = MAX_PATH;
    UINT m = MAX_PATH;
    if ((find(0, kernel, nullptr, nullptr, current.data(), &n, dest.data(), &m) & VFF_BUFFTOOSMALL) != 0 || m == 0) {
        return false;
    }
    n = MAX_PATH;
    std::array<Char, 2> dot = {'.', '\0'};
    return install(0, missing.data(), missing.data(), dot.data(), dot.data(), dot.data(), current.data(), &n) != 0 &&
           lang(0x409, dest.data(), MAX_PATH) != 0;
}
bool other_exports(HMODULE dll) {
    auto ka = std::to_array("kernel32.dll");
    auto kw = std::to_array(L"kernel32.dll");
    auto ma = std::to_array("absent.step0");
    auto mw = std::to_array(L"absent.step0");
    if (!utilities(get<decltype(&VerFindFileA)>(dll, "VerFindFileA"),
                   get<decltype(&VerInstallFileA)>(dll, "VerInstallFileA"),
                   get<decltype(&VerLanguageNameA)>(dll, "VerLanguageNameA"), ka.data(), ma)) {
        return false;
    }
    return utilities(get<decltype(&VerFindFileW)>(dll, "VerFindFileW"),
                     get<decltype(&VerInstallFileW)>(dll, "VerInstallFileW"),
                     get<decltype(&VerLanguageNameW)>(dll, "VerLanguageNameW"), kw.data(), mw);
}
bool optional_export(HMODULE dll) {
    const auto by_handle = get<int(WINAPI*)(DWORD, HANDLE, LPVOID*, PDWORD)>(dll, "GetFileVersionInfoByHandle");
    DWORD length = 0;
    LPVOID data = nullptr;
    SetLastError(ERROR_SUCCESS);
    return by_handle(0, nullptr, &data, &length) == 0 && GetLastError() == ERROR_CALL_NOT_IMPLEMENTED;
}
// Do not infer silence from a worker that has not finished yet.
bool released(const tgwv2::Path& requested) {
    for (int attempt = 0; attempt < 200; ++attempt) {
        if (GetModuleHandleW(requested.data()) == nullptr) {
            return GetModuleHandleW(L"TGWV2Host.dll") == nullptr &&
                   GetModuleHandleW(L"TGWV2_DeepFront.dll") == nullptr &&
                   GetModuleHandleW(L"TGWV2_LuaBridge.dll") == nullptr;
        }
        Sleep(10);
    }
    return false;
}
int check_exports(HMODULE dll) {
    if (!resource_a(dll)) {
        return 4;
    }
    if (!resource_w(dll)) {
        return 5;
    }
    if (!other_exports(dll)) {
        return 6;
    }
    if (!optional_export(dll)) {
        return 7;
    }
    return 0;
}
int handle_write_spec(std::string_view mode) {
    const bool is_step2 = mode.starts_with("step2-write-spec");
    tgwv2::Path path{};
    const std::wstring_view leaf = is_step2 ? L"tgwv2_modules\\step2.spec" : L"tgwv2_modules\\step1.spec";
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, leaf)) {
        return 30;
    }
    const DWORD bad_size =
        (mode == "step1-write-spec-bad-size" || mode == "step2-write-spec-bad-size") ? 0x1234000UL : 0UL;
    const bool bad_pro = mode == "step1-write-spec-bad-prologue" || mode == "step2-write-spec-bad-prologue";
    const bool bad_find = mode == "step2-write-spec-bad-find";
    return tgwv2::fake_step1::write_fake_spec(path,
                                              {
                                                  .schema = is_step2 ? 2UL : 1UL,
                                                  .image_size_override = bad_size,
                                                  .corrupt_prologue = bad_pro,
                                                  .corrupt_find_prologue = bad_find,
                                              })
               ? 0
               : 31;
}
int handle_write_bridge_spec(std::string_view mode) {
    tgwv2::Path path{};
    const bool is_client = mode.starts_with("client-write-spec");
    const std::wstring_view leaf = is_client ? L"tgwv2_modules\\client_bridge.spec" : L"tgwv2_modules\\bridge.spec";
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, leaf)) {
        return 32;
    }
    const DWORD bad_size = mode == "step3-write-spec-bad-size" ? 0x20000UL : 0UL;
    const unsigned long log_only =
        (mode == "step3-write-spec-writes" || mode == "client-write-spec-writes") ? 0UL : 1UL;
    const bool bad_hook = mode == "step3-write-spec-bad-hook";
    const bool bad_api = mode == "step3-write-spec-bad-api";
    return tgwv2::fake_step3::write_bridge_spec(path,
                                                {
                                                    .image_size_override = bad_size,
                                                    .log_only = log_only,
                                                    .corrupt_hook_prologue = bad_hook,
                                                    .corrupt_api_prologue = bad_api,
                                                })
               ? 0
               : 33;
}
bool is_step2_armed_mode(std::string_view mode) {
    return mode == "step2-positive" || mode == "step2-depth1" || mode == "step2-marker-override" ||
           mode == "step2-unknown-region" || mode == "step2-missing-map" || mode == "step2-strategic-map" ||
           mode == "step2-bad-mgr";
}
struct Step3Baseline {
    unsigned char orig_cg = 0;
    unsigned char orig_lc = 0;
};
Step3Baseline capture_step3_baseline() {
    tgwv2::fake_step3::init_world();
    const auto* cg = reinterpret_cast<const unsigned char*>(&tgwv2::fake_step3::fake_call_global_function);
    const auto* lc = reinterpret_cast<const unsigned char*>(&tgwv2::fake_step3::fake_lua_close);
    return {.orig_cg = cg[0], .orig_lc = lc[0]};
}
constexpr bool carryover_spec_check() {
    constexpr std::string_view kGood7 =
        "schema=7\nbuild=17044257\nimage_size=0x10000\nlog_only=1\n"
        "recreate_rva=0x1000\nrecreate_patch_len=5\nrecreate_prologue=00112233445566778899aabbccddeeff\n"
        "cache_data_rva=0x1100\ncache_data_patch_len=5\ncache_data_prologue=00112233445566778899aabbccddeeff\n"
        "load_save_rva=0x1200\nload_save_patch_len=5\nload_save_prologue=00112233445566778899aabbccddeeff\n"
        "sell_structure_rva=0x1240\nsell_structure_patch_len=5\nsell_structure_prologue="
        "00112233445566778899aabbccddeeff\n"
        "upgrade_structure_rva=0x1280\nupgrade_structure_patch_len=5\nupgrade_structure_prologue="
        "00112233445566778899aabbccddeeff\n"
        "validate_place_rva=0x12c0\nvalidate_place_patch_len=5\nvalidate_place_prologue="
        "00112233445566778899aabbccddeeff\n"
        "fn_get_current_instance=0x1300:0011223344556677\nfn_get_comp_by_type_id=0x1310:0011223344556677\n"
        "fn_apply_damage=0x1320:0011223344556677\nfn_damage_ctx_ctor=0x1330:0011223344556677\n"
        "fn_damage_ctx_dtor=0x1340:0011223344556677\n"
        "fn_get_connector_points=0x1360:0011223344556677\nfn_get_adjacent_edges=0x1370:0011223344556677\n"
        "fn_get_object_on_edge=0x1380:0011223344556677\nfn_engine_free=0x1390:0011223344556677\n"
        "fn_get_object_type=0x13a0:0011223344556677\nfn_get_type_comp=0x13b0:0011223344556677\n"
        "fn_place_ent_default=0x13c0:0011223344556677\nfn_place_ent_init=0x13d0:0011223344556677\n"
        "fn_place_ent_dtor=0x13e0:0011223344556677\nfn_find_snap=0x13f0:0011223344556677\n"
        "fn_engine_alloc=0x1420:0011223344556677\nfn_set_clear=0x1430:0011223344556677\n"
        "fn_get_terrain_region_bits=0x1438:0011223344556677\n"
        "rva_tactical_region_id=0x2000\nrva_comp_id_damageable=0x2010\nrva_comp_id_trench=0x2020\n"
        "rva_comp_id_structure=0x2030\nrva_vt_dmg_primary=0x2040\nrva_vt_dmg_secondary=0x2050\n"
        "rva_vt_trench_primary=0x2060\nrva_vt_trench_secondary=0x2070\nrva_ret_tactical_return=0x1400\n"
        "rva_rtti_player=0x2080\nrva_type_comp_id_struct=0x2090\nrva_type_comp_id_snap=0x20a0\n"
        "rva_comp_id_position=0x20b0\nrva_ret_sell_setup_occ=0x1440\nrva_ret_build_impl=0x1450\n"
        "rva_ret_build_ai=0x1460\nrva_ret_build_alt=0x1470\n"
        "off_inst_obj_mgr=0x8\noff_obj_mgr_find_vslot=0x8\noff_dmg_cur_hp=0x10\noff_dmg_max_hp=0x14\n"
        "off_dmg_sec_vt=0x18\noff_dmg_ctx_flags=0x8\noff_trench_occ_vec=0x10\noff_trench_sec_vt=0x28\n"
        "off_inst_settings=0x10\noff_settings_strategic=0x8\noff_go_id=0x8\noff_go_flags=0x10\n"
        "off_go_get_owner_vslot=0x8\noff_player_get_grid_vslot=0x8\noff_go_get_type_vslot=0x10\n"
        "off_snap_required=0x8\noff_place_ent_set=0x40\noff_place_ent_size=0xa8\noff_place_flags=0x2a0\n"
        "off_comp_owner=0x10\noff_pos_x=0x18\noff_pos_y=0x1c\noff_place_x=0x18\noff_place_y=0x1c\n"
        "off_place_reason=0x18\n";
    tgwv2::carryover_spec::CarryoverSpec parsed{};
    return tgwv2::carryover_spec::parse(kGood7, parsed) && parsed.schema == 7UL && parsed.log_only == 1UL &&
           !tgwv2::carryover_spec::parse(kGood7.substr(1), parsed) &&
           !tgwv2::carryover_spec::parse(kGood7.substr(0, kGood7.size() - 1U), parsed);
}
static_assert(carryover_spec_check());
constexpr bool client_host_spec_check() {
    constexpr std::string_view kGoodClientHost =
        "schema=1\nbuild=17044257\nfile_size=65536\n"
        "file_sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
        "image_size=0x10000\nlog_only=1\nenable_bridge=1\nenable_held_ground=0\nenable_scars=0\n";
    constexpr std::string_view kWithGfx0 =
        "schema=1\nbuild=17044257\nfile_size=65536\n"
        "file_sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
        "image_size=0x10000\nlog_only=1\nenable_bridge=1\nenable_held_ground=0\nenable_scars=0\nenable_graphics=0\n";
    constexpr std::string_view kWithGfx1 =
        "schema=1\nbuild=17044257\nfile_size=65536\n"
        "file_sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
        "image_size=0x10000\nlog_only=1\nenable_bridge=1\nenable_held_ground=0\nenable_scars=0\nenable_graphics=1\n";
    constexpr std::string_view kBadGfx2 =
        "schema=1\nbuild=17044257\nfile_size=65536\n"
        "file_sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
        "image_size=0x10000\nlog_only=1\nenable_bridge=1\nenable_held_ground=0\nenable_scars=0\nenable_graphics=2\n";
    constexpr std::string_view kBadTrail =
        "schema=1\nbuild=17044257\nfile_size=65536\n"
        "file_sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
        "image_size=0x10000\nlog_only=1\nenable_bridge=1\nenable_held_ground=0\nenable_scars=0\nunexpected_key=0\n";
    tgwv2::client_host_spec::ClientHostSpec parsed{};
    const bool base_ok = tgwv2::client_host_spec::parse(kGoodClientHost, parsed) && parsed.schema == 1UL &&
                         parsed.file_size == 65536UL && parsed.enable_bridge == 1UL &&
                         parsed.enable_held_ground == 0UL && parsed.enable_scars == 0UL &&
                         parsed.enable_graphics == 0UL;
    const bool gfx_ok = tgwv2::client_host_spec::parse(kWithGfx0, parsed) && parsed.enable_graphics == 0UL &&
                        tgwv2::client_host_spec::parse(kWithGfx1, parsed) && parsed.enable_graphics == 1UL;
    const bool reject_ok =
        !tgwv2::client_host_spec::parse(kBadGfx2, parsed) && !tgwv2::client_host_spec::parse(kBadTrail, parsed) &&
        !tgwv2::client_host_spec::parse(kGoodClientHost.substr(1), parsed) &&
        !tgwv2::client_host_spec::parse(kGoodClientHost.substr(0, kGoodClientHost.size() - 1U), parsed);
    return base_ok && gfx_ok && reject_ok;
}
static_assert(client_host_spec_check());

int handle_write_carryover_spec(std::string_view mode) {
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, L"tgwv2_modules\\carryover.spec")) {
        return 34;
    }
    const bool live = mode == "step4-write-spec-writes" || mode == "step4-write-spec-remains-live";
    const bool with_remains = mode == "step4-write-spec-remains-live" || mode == "step4-write-spec-remains-dry" ||
                              mode == "step4-write-spec-bad-remains";
    return tgwv2::fake_step4::write_carryover_spec_file(path, {
                                                                  .log_only = live ? 0UL : 1UL,
                                                                  .bad_helper = mode == "step4-write-spec-bad-helper",
                                                                  .bad_hook = mode == "step4-write-spec-bad-hook",
                                                                  .with_remains = with_remains,
                                                                  .bad_remains = mode == "step4-write-spec-bad-remains",
                                                              });
}
int wait_for_workshop_log_line() {
    tgwv2::Path log_path{};
    if (!tgwv2::module_path(nullptr, log_path)) {
        return 40;
    }
    std::array<wchar_t, 96> rel{};
    const int n =
        _snwprintf(rel.data(), rel.size(), L"play-evidence\\P107w\\loader\\step3-%lu.log", GetCurrentProcessId());
    if (n <= 0 || static_cast<std::size_t>(n) >= rel.size() || !tgwv2::sibling(log_path, rel.data())) {
        return 41;
    }
    std::array<char, 4096> buf{};
    for (int attempt = 0; attempt < 250; ++attempt) {
        HANDLE f = CreateFileW(log_path.data(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (f != INVALID_HANDLE_VALUE) {
            DWORD got = 0;
            const BOOL ok = ReadFile(f, buf.data(), static_cast<DWORD>(buf.size()), &got, nullptr);
            static_cast<void>(CloseHandle(f));
            if (ok != 0 && std::string_view(buf.data(), got).find("event=workshop_loader ") != std::string_view::npos) {
                return 0;
            }
        }
        Sleep(20UL);
    }
    return 42;
}

int handle_write_client_hg_spec(std::string_view mode) {
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, L"tgwv2_modules\\client_held_ground.spec")) {
        return 35;
    }
    const unsigned long log_only = mode == "client-hg-write-spec-dry" ? 1UL : 0UL;
    return tgwv2::fake_client_hg::write_client_hg_spec_file(path, log_only, mode == "client-hg-write-spec-bad-pro");
}

int handle_write_client_scars_spec(std::string_view mode) {
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, L"tgwv2_modules\\client_scars.spec")) {
        return 36;
    }
    const unsigned long log_only = mode == "client-scars-write-spec-dry" ? 1UL : 0UL;
    return tgwv2::fake_client_scars::write_client_scars_spec_file(path, log_only,
                                                                  mode == "client-scars-write-spec-bad-pro");
}

int handle_write_ai_hooks_spec(std::string_view mode) {
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, L"tgwv2_modules\\ai_hooks.spec")) {
        return 37;
    }
    const unsigned long log_only = mode == "ai-hooks-write-spec-dry" ? 1UL : 0UL;
    return tgwv2::fake_ai_hooks::write_ai_hooks_spec_file(path, log_only);
}

bool is_ai_hooks_mode(std::string_view mode) {
    return mode == "ai-hooks-live" || mode == "ai-hooks-dry-run" || mode == "ai-hooks-absent" ||
           mode == "ai-hooks-log-only-mismatch" || mode == "ai-hooks-corrupt-spec";
}

bool is_client_hg_mode(std::string_view mode) {
    return mode == "client-hg-live" || mode == "client-hg-dry-run" || mode == "client-hg-unmodded" ||
           mode == "client-hg-multiplayer";
}

bool is_client_scars_mode(std::string_view mode) {
    return mode == "client-scars-live" || mode == "client-scars-boot-false" || mode == "client-scars-dry-run";
}

bool is_client_gfx_look_mode(std::string_view mode) {
    return mode == "client-gfx-look-boot1" || mode == "client-gfx-look-boot2" || mode == "client-gfx-look-boot3" ||
           mode == "client-gfx-look-dx11" || mode == "client-gfx-look-faulted" || mode == "client-gfx-look-trial" ||
           mode == "client-gfx-look-dryrun" || mode == "client-gfx-look-corrupt" ||
           mode == "client-gfx-look-crash-stopped";
}

bool is_step3_only_mode(std::string_view mode) {
    return mode == "step3-positive" || mode == "step3-writes" || mode == "step3-workshop-host" ||
           mode == "step3-workshop-writes" || mode == "client-positive" || mode == "client-writes" ||
           mode == "client-core-disabled" || mode == "client-stale-latch" || mode == "client-stale-latch-reset" ||
           is_client_gfx_look_mode(mode);
}

int run_step3_mode(std::string_view mode, const Step3Baseline& step3_base) {
    if (is_client_gfx_look_mode(mode)) {
        return tgwv2::fake_step3::verify_client_graphics_bridge(step3_base.orig_cg, step3_base.orig_lc, mode);
    }
    if (mode == "client-positive" || mode == "client-writes" || mode == "client-core-disabled" ||
        mode == "client-stale-latch" || mode == "client-stale-latch-reset") {
        const bool is_stale = mode == "client-stale-latch" || mode == "client-stale-latch-reset";
        return tgwv2::fake_step3::verify_client_bridge(step3_base.orig_cg, step3_base.orig_lc,
                                                       {
                                                           .log_only = mode == "client-positive",
                                                           .core_loaded = !is_stale,
                                                           .core_crash_stopped = is_stale,
                                                           .reset_core_stop = mode == "client-stale-latch-reset",
                                                       });
    }
    const bool is_workshop = mode == "step3-workshop-host" || mode == "step3-workshop-writes";
    if (is_workshop) {
        if (const int wait_rc = wait_for_workshop_log_line(); wait_rc != 0) {
            return wait_rc;
        }
    }
    const bool log_only = mode != "step3-writes" && mode != "step3-workshop-writes";
    return tgwv2::fake_step3::verify_step3_bridge(step3_base.orig_cg, step3_base.orig_lc, log_only, is_workshop);
}

struct RunBaselines {
    tgwv2::fake_step1::BaselineBatch step1{};
    Step3Baseline step3{};
    tgwv2::fake_client_hg::HgBaseline hg{};
    tgwv2::fake_client_scars::ScarsBaseline scars{};
};

bool is_step4_armed_mode(std::string_view mode) {
    return mode == "step4-positive" || mode == "step4-writes" || mode == "step4-remains-live" ||
           mode == "step4-remains-off" || mode == "step4-remains-dry" || mode == "step4-remains-default-toggle";
}

bool dispatch_armed_mode(std::string_view mode, const RunBaselines& bases, int& out_rc) {
    if (mode == "step1-positive" || mode == "step1-bad-vtable") {
        out_rc = tgwv2::fake_step1::verify_armed_readonly(bases.step1, mode == "step1-bad-vtable");
        return true;
    }
    if (is_step2_armed_mode(mode)) {
        if (mode == "step2-positive" && !verify_maps_limits()) {
            out_rc = 91;
            return true;
        }
        out_rc = tgwv2::fake_step1::verify_step2_swap(bases.step1, mode);
        return true;
    }
    if (is_step3_only_mode(mode)) {
        out_rc = run_step3_mode(mode, bases.step3);
        return true;
    }
    if (is_client_hg_mode(mode)) {
        out_rc = tgwv2::fake_client_hg::exercise_client_hg(mode, bases.hg);
        return true;
    }
    if (is_client_scars_mode(mode)) {
        out_rc = tgwv2::fake_client_scars::exercise_client_scars(
            mode, {.scars = bases.scars, .orig_cg = bases.step3.orig_cg, .orig_lc = bases.step3.orig_lc});
        return true;
    }
    if (is_step4_armed_mode(mode)) {
        out_rc = tgwv2::fake_step4::exercise_step4(mode, bases.step1, bases.step3.orig_cg, bases.step3.orig_lc);
        return true;
    }
    if (is_ai_hooks_mode(mode)) {
        out_rc = tgwv2::fake_ai_hooks::exercise_ai_hooks(mode, bases.step3.orig_cg, bases.step3.orig_lc);
        return true;
    }
    return false;
}

int finish_proxy(HMODULE dll, const tgwv2::Path& requested, std::string_view mode, const RunBaselines& bases) {
    if (mode != "nocall") {
        if (const int failed = check_exports(dll); failed != 0) {
            return failed;
        }
    }
    int armed_rc = 0;
    if (dispatch_armed_mode(mode, bases, armed_rc)) {
        return armed_rc;
    }
    if (FreeLibrary(dll) == 0) {
        return 8;
    }
    return released(requested) ? 0 : 9;
}
bool is_write_spec_mode(std::string_view mode) {
    return mode.starts_with("step1-write-spec") || mode.starts_with("step2-write-spec") ||
           mode.starts_with("step3-write-spec") || mode.starts_with("step4-write-spec") ||
           mode.starts_with("client-write-spec") || mode.starts_with("client-hg-write-spec") ||
           mode.starts_with("client-scars-write-spec") || mode.starts_with("ai-hooks-write-spec");
}
int handle_write_mode(std::string_view mode) {
    if (mode.starts_with("ai-hooks-write-spec")) {
        return handle_write_ai_hooks_spec(mode);
    }
    if (mode.starts_with("client-scars-write-spec")) {
        return handle_write_client_scars_spec(mode);
    }
    if (mode.starts_with("client-hg-write-spec")) {
        return handle_write_client_hg_spec(mode);
    }
    if (mode.starts_with("step4-write-spec")) {
        return handle_write_carryover_spec(mode);
    }
    if (mode.starts_with("step3-write-spec") || mode.starts_with("client-write-spec")) {
        return handle_write_bridge_spec(mode);
    }
    return handle_write_spec(mode);
}
RunBaselines prepare_baselines(std::string_view mode) {
    const bool step4_mode = is_step4_armed_mode(mode) || is_ai_hooks_mode(mode);
    const bool armed_mode =
        mode == "step1-positive" || mode == "step1-bad-vtable" || is_step2_armed_mode(mode) || step4_mode;
    const bool scars_mode = is_client_scars_mode(mode);
    const bool step3_mode = is_step3_only_mode(mode) || step4_mode || scars_mode;
    if (step4_mode) {
        tgwv2::fake_step4::init_world4();
    }
    return {
        .step1 = armed_mode ? tgwv2::fake_step1::capture_baseline() : tgwv2::fake_step1::BaselineBatch{},
        .step3 = step3_mode ? capture_step3_baseline() : Step3Baseline{},
        .hg = is_client_hg_mode(mode) ? tgwv2::fake_client_hg::capture_hg_baseline()
                                      : tgwv2::fake_client_hg::HgBaseline{},
        .scars =
            scars_mode ? tgwv2::fake_client_scars::capture_scars_baseline() : tgwv2::fake_client_scars::ScarsBaseline{},
    };
}
int exercise(std::string_view mode) {
    if (is_write_spec_mode(mode)) {
        return handle_write_mode(mode);
    }
    const RunBaselines bases = prepare_baselines(mode);
    const auto* const leaf = mode == "elsewhere" ? L"other\\version.dll" : L"version.dll";
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, leaf)) {
        return 1;
    }
    auto requested = path;
    if (mode == "uppercase" && !tgwv2::sibling(requested, L"VERSION.DLL")) {
        return 10;
    }
    HMODULE dll = LoadLibraryExW(requested.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!tgwv2::exact_path(dll, path)) {
        return 3;
    }
    return finish_proxy(dll, requested, mode, bases);
}
} // namespace
int main(int argc, const char* const* argv) {
    return exercise(argc > 1 ? argv[1] : "");
}
