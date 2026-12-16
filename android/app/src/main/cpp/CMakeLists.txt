cmake_minimum_required(VERSION 3.22.1)
project(money_manager_restore_fs LANGUAGES CXX)

add_library(
    money_manager_restore_fs
    SHARED
    restore_fs_inspector.cpp
    restore_receipts_directory_rename_jni.cpp
    restore_receipts_directory_transaction_jni.cpp
)

target_compile_features(money_manager_restore_fs PRIVATE cxx_std_17)
target_compile_options(money_manager_restore_fs PRIVATE -Wall -Wextra -Werror)
