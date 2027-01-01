cmake_minimum_required(VERSION 3.22)
project(mojj_reference LANGUAGES C CXX)

# Build only the pinned upstream library, without samples or installation.
add_subdirectory("${BOX2D_SOURCE}" upstream EXCLUDE_FROM_ALL)
add_executable(reference reference.c)
target_link_libraries(reference PRIVATE box2d::box2d)
if(UNIX)
    target_link_libraries(reference PRIVATE m)
endif()
