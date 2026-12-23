cmake_minimum_required(VERSION 3.14)
project(openwalnut_voice_ring LANGUAGES CXX)
if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8 OR CMAKE_GENERATOR_PLATFORM MATCHES "[Aa][Rr][Mm]")
  message(FATAL_ERROR "OpenWalnut Voice Ring requires Windows x64")
endif()
set(openwalnut_voice_ring_bundled_libraries
  "${CMAKE_CURRENT_SOURCE_DIR}/owvrcore.dll" PARENT_SCOPE)
