# The generation of the Windows packages: the plugins are installed in
# "C:\Program Files\Vamp Plugins" with Inno Setup (with a component per
# plugin, which allows the selection at the installation).
message(STATUS "Preparing Windows package")

set(OS_NAME "Windows")
set(JOB_NAME "Build::Windows")
set(WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/Windows")
file(REMOVE_RECURSE "${WORKING_DIRECTORY}")
file(MAKE_DIRECTORY "${WORKING_DIRECTORY}")
set(TEMP_DIRECTORY "${WORKING_DIRECTORY}/Temp")

pvp_write_about_header("${WORKING_DIRECTORY}")

# The [InstallDelete] entries of a plugin that remove its previous versions
# (the legacy library + cat files and the .vamp bundle under all the names
# under which the plugin can have been installed, see pvp_get_install_names)
# and the models of the previous versions of the plugin installed outside of
# the Vamp directory (e.g. the VAX and Whisper models in the ProgramData
# directory). The suffix is appended to each entry (e.g. the component of the
# plugin in the bundle installer).
function(pvp_get_install_deletes plugin_name suffix out_deletes)
  pvp_get_install_names("${plugin_name}" PLUGIN_INSTALL_NAMES)
  set(DELETES "")
  foreach(PLUGIN_INSTALL_NAME ${PLUGIN_INSTALL_NAMES})
    string(APPEND DELETES "Type: files; Name: \"{app}\\${PLUGIN_INSTALL_NAME}.dll\"${suffix}\n")
    string(APPEND DELETES "Type: files; Name: \"{app}\\${PLUGIN_INSTALL_NAME}.cat\"${suffix}\n")
    string(APPEND DELETES "Type: filesandordirs; Name: \"{app}\\${PLUGIN_INSTALL_NAME}.vamp\"${suffix}\n")
  endforeach()
  if(DEFINED ${plugin_name}_LEGACY_MODELS AND NOT "${${plugin_name}_LEGACY_MODELS}" STREQUAL "")
    string(APPEND DELETES "Type: filesandordirs; Name: \"{commonappdata}\\Ircam\\${${plugin_name}_LEGACY_MODELS}\"${suffix}\n")
  endif()
  set(${out_deletes} "${DELETES}" PARENT_SCOPE)
endfunction()

function(pvp_finalize_plugin plugin_name plugin_version)
  pvp_append_about(${plugin_name} ${plugin_version} "${WORKING_DIRECTORY}/About.txt")
  pvp_extract_bundle("${plugin_name}" "${OS_NAME}" "${TEMP_DIRECTORY}" BUNDLE_NAME)
  if(NOT BUNDLE_NAME STREQUAL "")
    file(COPY "${TEMP_DIRECTORY}/${BUNDLE_NAME}" DESTINATION "${WORKING_DIRECTORY}")
  else()
    pvp_copy_files("${TEMP_DIRECTORY}" "dll" "${WORKING_DIRECTORY}")
    pvp_copy_files("${TEMP_DIRECTORY}" "cat" "${WORKING_DIRECTORY}")
  endif()
  set(${plugin_name}_BUNDLE_NAME "${BUNDLE_NAME}" PARENT_SCOPE)
  set(${plugin_name}_PLUGIN_VERSION "${plugin_version}" PARENT_SCOPE)
  list(APPEND PVP_PLUGINS ${plugin_name})
  set(PVP_PLUGINS "${PVP_PLUGINS}" PARENT_SCOPE)
  file(REMOVE_RECURSE "${TEMP_DIRECTORY}")
endfunction()

pvp_prepare_plugins()

# Check that all the files of the plugins (the .vamp bundle or the legacy
# library + cat files) have been retrieved.
foreach(PLUGIN_NAME ${PVP_PLUGINS})
  if(NOT ${PLUGIN_NAME}_BUNDLE_NAME STREQUAL "")
    set(PLUGIN_REQUIRED_FILES "${${PLUGIN_NAME}_BUNDLE_NAME}")
  else()
    set(PLUGIN_REQUIRED_FILES "${PLUGIN_NAME}.dll" "${PLUGIN_NAME}.cat")
  endif()
  foreach(REQUIRED_FILE ${PLUGIN_REQUIRED_FILES})
    if(NOT EXISTS "${WORKING_DIRECTORY}/${REQUIRED_FILE}")
      message(FATAL_ERROR "The file ${REQUIRED_FILE} is missing to generate the Windows package.")
    endif()
  endforeach()
endforeach()

# Generate one bundle installer per group (e.g. Partiels Vamp Plugins
# Speech-install.exe) with a component per plugin of the group (the plugins
# can be selected at the installation). The group-dependent and the
# plugin-dependent sections of the Inno Setup script (the components, the
# removal of the previous versions of the plugins and the files of the
# plugins) are generated from the plugins.json definitions and the script is
# configured from the resource/windows-package.iss.in template.
find_program(ISCC_EXE "iscc" HINTS "C:/Program Files (x86)/Inno Setup 6" REQUIRED)
foreach(GROUP_NAME ${PVP_ALL_GROUPS})
  pvp_get_group_plugins("${GROUP_NAME}" "${PVP_PLUGINS}" GROUP_PLUGINS)
  if(NOT GROUP_PLUGINS)
    continue()
  endif()
  set(PVP_GROUP_NAME "${GROUP_NAME}")
  pvp_get_group_installer_name("${GROUP_NAME}" PVP_GROUP_INSTALLER_NAME)
  pvp_write_group_about("${GROUP_PLUGINS}" "${WORKING_DIRECTORY}/About-${GROUP_NAME}.txt")
  set(PVP_COMPONENTS "")
  set(PVP_INSTALL_DELETES "")
  set(PVP_FILES "")
  foreach(PLUGIN_NAME ${GROUP_PLUGINS})
    pvp_get_lower_name("${PLUGIN_NAME}" COMPONENT_NAME)
    string(APPEND PVP_COMPONENTS "Name: \"${COMPONENT_NAME}\"; Description: \"${PLUGIN_NAME}\"; Types: full\n")
    pvp_get_install_deletes("${PLUGIN_NAME}" "; Components: ${COMPONENT_NAME}" PLUGIN_INSTALL_DELETES)
    string(APPEND PVP_INSTALL_DELETES "${PLUGIN_INSTALL_DELETES}")
    if(NOT ${PLUGIN_NAME}_BUNDLE_NAME STREQUAL "")
      # Inno Setup only matches files and wildcards in Source (a directory name
      # alone matches nothing), therefore the contents of the .vamp bundle are
      # installed with the "dir\*" wildcard form (into the bundle directory of
      # the destination).
      string(APPEND PVP_FILES "Source: \"{#MyPackageFolder}\\${${PLUGIN_NAME}_BUNDLE_NAME}\\*\"; DestDir: \"{app}\\${${PLUGIN_NAME}_BUNDLE_NAME}\"; Components: ${COMPONENT_NAME}; Flags: recursesubdirs createallsubdirs\n")
    else()
      string(APPEND PVP_FILES "Source: \"{#MyPackageFolder}\\${PLUGIN_NAME}.dll\"; DestDir: \"{app}\"; Components: ${COMPONENT_NAME}; Flags: ignoreversion\n")
      string(APPEND PVP_FILES "Source: \"{#MyPackageFolder}\\${PLUGIN_NAME}.cat\"; DestDir: \"{app}\"; Components: ${COMPONENT_NAME}; Flags: ignoreversion\n")
    endif()
  endforeach()
  set(GROUP_SCRIPT_PATH "${WORKING_DIRECTORY}/windows-package-${GROUP_NAME}.iss")
  configure_file("${PVP_RESOURCE_DIR}/windows-package.iss.in" "${GROUP_SCRIPT_PATH}" @ONLY)

  execute_process(COMMAND ${ISCC_EXE} "/DMyAppVerName=${PVP_BUILD_TAG}" "/DMyPackageFolder=${WORKING_DIRECTORY}" "/O${WORKING_DIRECTORY}" "${GROUP_SCRIPT_PATH}" RESULT_VARIABLE ISCC_RESULT)
  if(NOT ISCC_RESULT EQUAL 0)
    message(FATAL_ERROR "The generation of the Windows installer ${PVP_GROUP_INSTALLER_NAME} failed (iscc error code ${ISCC_RESULT}).")
  endif()
  file(COPY "${WORKING_DIRECTORY}/${PVP_GROUP_INSTALLER_NAME}-install.exe" DESTINATION "${PVP_OUTPUT_DIRECTORY}")
endforeach()

# Generate one installer per plugin with the windows-plugin-package template.
# The [InstallDelete] entries of the plugin are written in the
# <plugin>-InstallDelete.iss file of the package folder, which is included by
# the template. The installer is copied in the Plugins directory of the
# repository next to the bundle installer.
if(PVP_GENERATE_PLUGIN_INSTALLERS)
  foreach(PLUGIN_NAME ${PVP_PLUGINS})
    set(PLUGIN_INSTALLER_PATH "${WORKING_DIRECTORY}/${PLUGIN_NAME}-install.exe")
    pvp_get_install_deletes("${PLUGIN_NAME}" "" PLUGIN_INSTALL_DELETES)
    file(WRITE "${WORKING_DIRECTORY}/${PLUGIN_NAME}-InstallDelete.iss" "${PLUGIN_INSTALL_DELETES}")
    set(ISCC_OPTIONS "/DMyAppVerName=${PVP_BUILD_TAG}" "/DMyPluginVerName=${${PLUGIN_NAME}_PLUGIN_VERSION}" "/DMyPackageFolder=${WORKING_DIRECTORY}" "/DMyPluginName=${PLUGIN_NAME}")
    if(NOT ${PLUGIN_NAME}_BUNDLE_NAME STREQUAL "")
      list(APPEND ISCC_OPTIONS "/DMyPluginBundleName=${${PLUGIN_NAME}_BUNDLE_NAME}")
    endif()
    execute_process(COMMAND ${ISCC_EXE} ${ISCC_OPTIONS} "/O${WORKING_DIRECTORY}" "${PVP_RESOURCE_DIR}/windows-plugin-package.iss" RESULT_VARIABLE ISCC_RESULT)
    if(NOT ISCC_RESULT EQUAL 0)
      message(FATAL_ERROR "The generation of the installer of ${PLUGIN_NAME} failed (iscc error code ${ISCC_RESULT}).")
    endif()
    file(COPY "${PLUGIN_INSTALLER_PATH}" DESTINATION "${PVP_OUTPUT_DIRECTORY}")
  endforeach()
endif()
