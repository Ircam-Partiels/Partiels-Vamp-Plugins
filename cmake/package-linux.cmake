# The generation of the Linux packages: the plugins are installed in "$HOME/vamp",
# the package is a directory that contains one bundle installation directory
# per group of plugins (e.g. Partiels-Vamp-Plugins-Speech-Linux) with an
# Install.sh script (the plugins can be selected with the arguments of the
# script, with the option --all, or interactively) and one standalone
# installation directory per plugin. This generation does not depend on the
# operating system.
message(STATUS "Preparing Linux package")

set(OS_NAME "Linux")
set(JOB_NAME "Build::Linux")
set(WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/Linux")
file(REMOVE_RECURSE "${WORKING_DIRECTORY}")
file(MAKE_DIRECTORY "${WORKING_DIRECTORY}")
set(TEMP_DIRECTORY "${WORKING_DIRECTORY}/Temp")

# The name of the bundle installation directory of a group (e.g.
# Partiels-Vamp-Plugins-Speech-Linux), which is also the name of its zip
# archive published by the continuous integration.
function(pvp_get_group_directory_name group_name out_name)
  pvp_get_group_installer_name("${group_name}" GROUP_INSTALLER_NAME)
  string(REPLACE " " "-" GROUP_DIRECTORY_NAME "${GROUP_INSTALLER_NAME}-Linux")
  set(${out_name} "${GROUP_DIRECTORY_NAME}" PARENT_SCOPE)
endfunction()

# The commands that remove the previous versions of the plugin (the legacy
# library + cat files and the .vamp bundle) and that copy the files of the
# plugin (the .vamp bundle or the legacy library + cat files) in the vamp
# directory of the user. The commands are shared by the installation block
# of the plugin (in the Install.sh script of the package) and by the
# standalone installer of the plugin.
function(pvp_plugin_commands plugin_name bundle_name out_commands)
  pvp_get_remove_commands("${plugin_name}" "clean_plugin" "$HOME/vamp" "" COMMANDS)
  # The models of the previous versions of the plugins were installed outside
  # of the vamp directory (e.g. the VAX and Whisper models), they are removed.
  pvp_get_legacy_models_commands("${plugin_name}" "$HOME/.config/Ircam" PLUGIN_LEGACY_MODELS_COMMANDS)
  string(APPEND COMMANDS "${PLUGIN_LEGACY_MODELS_COMMANDS}")
  string(APPEND COMMANDS "\n")
  if(NOT bundle_name STREQUAL "")
    string(APPEND COMMANDS "    cp -R \"$ThisPath/${bundle_name}\" \"$HOME/vamp/\"\n")
  else()
    string(APPEND COMMANDS "    cp -f \"$ThisPath/${plugin_name}.so\" \"$ThisPath/${plugin_name}.cat\" \"$HOME/vamp/\"\n")
  endif()
  set(${out_commands} "${COMMANDS}" PARENT_SCOPE)
endfunction()

# The installation blocks of the plugins are generated from the
# resource/linux-install-block.sh.in template during their preparation and
# the Install.sh script of each group is assembled at the end of the
# generation so that the plugins can be selected by the user at the
# installation.
set(PVP_PLUGINS "")

function(pvp_finalize_plugin plugin_name plugin_version)
  pvp_extract_bundle("${plugin_name}" "${OS_NAME}" "${TEMP_DIRECTORY}" BUNDLE_NAME)

  # The files of the plugin are copied in the bundle installation directory
  # of its group and the installation block of the plugin (that only runs if
  # the user selected the plugin) is stored for the Install.sh script of the
  # group.
  pvp_plugin_commands("${plugin_name}" "${BUNDLE_NAME}" PVP_PLUGIN_COMMANDS)
  set(PLUGIN_NAME "${plugin_name}")
  configure_file("${PVP_RESOURCE_DIR}/linux-install-block.sh.in" "${CMAKE_CURRENT_BINARY_DIR}/InstallBlock.sh" @ONLY)
  file(READ "${CMAKE_CURRENT_BINARY_DIR}/InstallBlock.sh" PLUGIN_INSTALL_BLOCK)
  file(REMOVE "${CMAKE_CURRENT_BINARY_DIR}/InstallBlock.sh")
  set(${plugin_name}_INSTALL_BLOCK "${PLUGIN_INSTALL_BLOCK}" PARENT_SCOPE)
  set(${plugin_name}_PLUGIN_VERSION "${plugin_version}" PARENT_SCOPE)
  pvp_get_group_directory_name("${${plugin_name}_GROUP}" GROUP_DIRECTORY_NAME)
  set(GROUP_DIRECTORY "${WORKING_DIRECTORY}/${GROUP_DIRECTORY_NAME}")
  file(MAKE_DIRECTORY "${GROUP_DIRECTORY}")
  if(NOT BUNDLE_NAME STREQUAL "")
    file(COPY "${TEMP_DIRECTORY}/${BUNDLE_NAME}" DESTINATION "${GROUP_DIRECTORY}")
  else()
    pvp_copy_files("${TEMP_DIRECTORY}" "so" "${GROUP_DIRECTORY}")
    pvp_copy_files("${TEMP_DIRECTORY}" "cat" "${GROUP_DIRECTORY}")
  endif()

  # Prepare the standalone package of the plugin: a directory that contains
  # the files of the plugin, an installation script (generated from the
  # resource/linux-plugin-install.sh.in template) that only installs this
  # plugin and an uninstallation script (generated from the
  # resource/linux-plugin-uninstall.sh.in template) that only removes this
  # plugin (without asking the user to select the plugins).
  if(PVP_GENERATE_PLUGIN_INSTALLERS)
    set(PLUGIN_DIRECTORY "${WORKING_DIRECTORY}/${plugin_name}")
    file(MAKE_DIRECTORY "${PLUGIN_DIRECTORY}")
    if(NOT BUNDLE_NAME STREQUAL "")
      file(COPY "${TEMP_DIRECTORY}/${BUNDLE_NAME}" DESTINATION "${PLUGIN_DIRECTORY}")
    else()
      file(COPY "${TEMP_DIRECTORY}/${plugin_name}.so" "${TEMP_DIRECTORY}/${plugin_name}.cat" DESTINATION "${PLUGIN_DIRECTORY}")
    endif()
    pvp_get_remove_commands("${plugin_name}" "uninstall_plugin" "\${VAMP_DIRECTORY}" "" PVP_PLUGIN_REMOVE_COMMANDS)
    pvp_get_legacy_models_commands("${plugin_name}" "$HOME/.config/Ircam" PVP_PLUGIN_LEGACY_MODELS_COMMANDS)
    configure_file("${PVP_RESOURCE_DIR}/linux-plugin-install.sh.in" "${PLUGIN_DIRECTORY}/Install.sh" @ONLY)
    file(CHMOD "${PLUGIN_DIRECTORY}/Install.sh" PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
    configure_file("${PVP_RESOURCE_DIR}/linux-plugin-uninstall.sh.in" "${PLUGIN_DIRECTORY}/Uninstall.sh" @ONLY)
    file(CHMOD "${PLUGIN_DIRECTORY}/Uninstall.sh" PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
  endif()

  list(APPEND PVP_PLUGINS ${plugin_name})
  set(PVP_PLUGINS "${PVP_PLUGINS}" PARENT_SCOPE)
  file(REMOVE_RECURSE "${TEMP_DIRECTORY}")
endfunction()

pvp_prepare_plugins()

# The Uninstall.sh script is assembled from the resource/linux-uninstall.sh.in
# template and the uninstallation blocks of all the plugins (it removes the
# plugins whether they have been installed with the bundle installer of any
# group or with the standalone packages of the plugins). The script is copied
# in the bundle installation directory of each group (see below).
string(REPLACE ";" " " PVP_PLUGINS_STRING "${PVP_ALL_PLUGINS}")
set(PVP_UNINSTALL_BLOCKS "")
foreach(PLUGIN_NAME ${PVP_ALL_PLUGINS})
  pvp_get_remove_commands("${PLUGIN_NAME}" "uninstall_plugin" "\${VAMP_DIRECTORY}" "" PVP_PLUGIN_REMOVE_COMMANDS)
  pvp_get_legacy_models_commands("${PLUGIN_NAME}" "$HOME/.config/Ircam" PVP_PLUGIN_LEGACY_MODELS_COMMANDS)
  set(PLUGIN_NAME "${PLUGIN_NAME}")
  configure_file("${PVP_RESOURCE_DIR}/linux-uninstall-block.sh.in" "${CMAKE_CURRENT_BINARY_DIR}/UninstallBlock.sh" @ONLY)
  file(READ "${CMAKE_CURRENT_BINARY_DIR}/UninstallBlock.sh" PLUGIN_UNINSTALL_BLOCK)
  file(REMOVE "${CMAKE_CURRENT_BINARY_DIR}/UninstallBlock.sh")
  string(APPEND PVP_UNINSTALL_BLOCKS "${PLUGIN_UNINSTALL_BLOCK}")
endforeach()
configure_file("${PVP_RESOURCE_DIR}/linux-uninstall.sh.in" "${CMAKE_CURRENT_BINARY_DIR}/Uninstall.sh" @ONLY)

# The Install.sh script of each group is assembled from the
# resource/linux-install.sh.in template and the installation blocks of the
# plugins of the group (in the order of their preparation). It allows the user
# to select the plugins to install:
#  - the plugins can be passed as arguments of the script,
#  - the option --all installs all the plugins of the group,
#  - otherwise the plugins are prompted one by one (with a terminal),
#  - without a terminal, all the plugins of the group are installed.
foreach(GROUP_NAME ${PVP_ALL_GROUPS})
  pvp_get_group_plugins("${GROUP_NAME}" "${PVP_PLUGINS}" GROUP_PLUGINS)
  if(NOT GROUP_PLUGINS)
    continue()
  endif()
  pvp_get_group_directory_name("${GROUP_NAME}" GROUP_DIRECTORY_NAME)
  set(GROUP_DIRECTORY "${WORKING_DIRECTORY}/${GROUP_DIRECTORY_NAME}")
  pvp_write_group_about("${GROUP_PLUGINS}" "${GROUP_DIRECTORY}/About.txt")
  string(REPLACE ";" " " PVP_PLUGINS_STRING "${GROUP_PLUGINS}")
  set(PVP_INSTALL_BLOCKS "")
  foreach(PLUGIN_NAME ${GROUP_PLUGINS})
    string(APPEND PVP_INSTALL_BLOCKS "${${PLUGIN_NAME}_INSTALL_BLOCK}")
  endforeach()
  configure_file("${PVP_RESOURCE_DIR}/linux-install.sh.in" "${GROUP_DIRECTORY}/Install.sh" @ONLY)
  file(CHMOD "${GROUP_DIRECTORY}/Install.sh" PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
  file(COPY "${CMAKE_CURRENT_BINARY_DIR}/Uninstall.sh" DESTINATION "${GROUP_DIRECTORY}" FILE_PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
endforeach()
file(REMOVE "${CMAKE_CURRENT_BINARY_DIR}/Uninstall.sh")

file(REMOVE_RECURSE "${TEMP_DIRECTORY}")
file(REMOVE_RECURSE "${PVP_OUTPUT_DIRECTORY}/Partiels-Vamp-Plugins-Linux")
file(RENAME "${WORKING_DIRECTORY}" "${PVP_OUTPUT_DIRECTORY}/Partiels-Vamp-Plugins-Linux")
