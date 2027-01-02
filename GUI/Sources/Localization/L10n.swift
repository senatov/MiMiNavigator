// L10n.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 05.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Localization strings for MiMiNavigator

import Foundation

// MARK: - Localization namespace
enum L10n {
    
    // MARK: - Common Buttons
    enum Button {
        static let ok = String(localized: "OK", comment: "OK button")
        static let cancel = String(localized: "Cancel", comment: "Cancel button")
        static let create = String(localized: "Create", comment: "Create button")
        static let delete = String(localized: "Delete", comment: "Delete button")
        static let copy = String(localized: "Copy", comment: "Copy button")
        static let move = String(localized: "Move", comment: "Move button")
        static let replace = String(localized: "Replace", comment: "Replace button")
        static let select = String(localized: "Select", comment: "Select button")
        static let close = String(localized: "Close", comment: "Close button")
    }
    
    // MARK: - Operation Progress
    enum Progress {
        static let startupAccess = String(localized: "Checking disk and folder access…", comment: "Startup access progress detail")
        static let checkingUpdates = String(localized: "Checking for updates…", comment: "Update check progress detail")
        static let refreshingFolder = String(localized: "Refreshing folder…", comment: "Folder refresh progress detail")
        static let discoveringTotal = String(localized: "Discovering total…", comment: "Progress detail while the operation total is unknown")
        static func discoveryFiles(_ discovered: Int, _ processed: Int, _ operation: String) -> String {
            String(localized: "\(discovered) files discovered · \(processed) \(operation)", comment: "Discovered and processed file counters while the total is unknown")
        }
        static func discoveryBytes(_ processed: String, _ operation: String, _ total: String, estimated: Bool) -> String {
            if estimated {
                return String(localized: "\(processed) \(operation) · ≈ \(total) estimated", comment: "Processed bytes and estimated total while discovering")
            }
            return String(localized: "\(processed) \(operation) · \(total) discovered", comment: "Processed and discovered bytes while the total is unknown")
        }
        static let leftPanel = String(localized: "Left panel", comment: "Left file panel name")
        static let rightPanel = String(localized: "Right panel", comment: "Right file panel name")
        static func loadingFolder(isLeft: Bool) -> String {
            let panel = isLeft ? leftPanel : rightPanel
            return String(localized: "Loading folder… · \(panel)", comment: "Panel navigation progress detail")
        }
    }

    // MARK: - Toolbar Buttons (labels only, hotkeys added dynamically)
    enum Toolbar {
        static let rename = String(localized: "Rename", comment: "Rename toolbar button")
        static let tempBackup = String(localized: "Temp-Backup", comment: "Temporary backup toolbar button")
        static let edit = String(localized: "Edit", comment: "Edit toolbar button")
        static let copy = String(localized: "Copy", comment: "Copy toolbar button")
        static let move = String(localized: "Move", comment: "Move toolbar button")
        static let newFolder = String(localized: "NewFolder", comment: "New folder toolbar button")
        static let delete = String(localized: "Delete", comment: "Delete toolbar button")
        static let settings = String(localized: "Settings", comment: "Settings toolbar button")
        static let console = String(localized: "Console", comment: "Console toolbar button")
        static let exit = String(localized: "Exit", comment: "Exit toolbar button")
    }
    
    // MARK: - Dialog Titles
    enum Dialog {
        // MARK: Copy
        enum Copy {
            static let title = String(localized: "Copy File?", comment: "Copy confirmation dialog title")
        }
        
        // MARK: Move
        enum Move {
            static let title = String(localized: "Move File?", comment: "Move confirmation dialog title")
        }
        
        // MARK: Delete
        enum Delete {
            static let title = String(localized: "Delete?", comment: "Delete confirmation dialog title")
            static let warning = String(localized: "⚠️ Will be moved to Trash", comment: "Delete warning message")
        }
        
        // MARK: Create Folder
        enum CreateFolder {
            static let title = String(localized: "Create New Folder", comment: "Create folder dialog title")
            static let placeholder = String(localized: "Folder name", comment: "Folder name placeholder")
            static let defaultName = String(localized: "New Folder", comment: "Default new folder name")
            static let locationLabel = String(localized: "Location:", comment: "Location label")
            static let enterNameLabel = String(localized: "Enter folder name:", comment: "Enter folder name label")
        }

        // MARK: Create File
        enum CreateFile {
            static let title = String(localized: "Create New File", comment: "Create file dialog title")
            static let placeholder = String(localized: "File name", comment: "File name placeholder")
            static let defaultName = String(localized: "New File.txt", comment: "Default new file name")
            static let enterNameLabel = String(localized: "Enter file name:", comment: "Enter file name label")
        }
        
        // MARK: Pack/Archive
        enum Pack {
            static func title(_ itemsDescription: String) -> String {
                String(localized: "Create Archive — \(itemsDescription)", comment: "Pack dialog title")
            }
            static let archiveNameLabel = String(localized: "Archive name:", comment: "Archive name label")
            static let saveToLabel = String(localized: "Save to:", comment: "Save to label")
            static let formatLabel = String(localized: "Format:", comment: "Format label")
            static let defaultArchiveName = String(localized: "Archive", comment: "Default archive name")
        }
        
        // MARK: Create Link
        enum CreateLink {
            static func title(_ fileName: String) -> String {
                String(localized: "Create link to \"\(fileName)\"", comment: "Create link dialog title")
            }
            static let linkNameLabel = String(localized: "Link name:", comment: "Link name label")
            static let typeLabel = String(localized: "Type:", comment: "Type label")
            static func inLocation(_ path: String) -> String {
                String(localized: "In: \(path)", comment: "Destination location")
            }
        }
        
        // MARK: File Already Exists
        enum FileExists {
            static let title = String(localized: "File Already Exists", comment: "File exists dialog title")
            static let replaceQuestion = String(localized: "Do you want to replace it?", comment: "Replace question")
            static let targetExists = String(localized: "Target file already exists:", comment: "Target exists message")
        }
    }
    
    // MARK: - Link Types
    enum LinkType {
        static let symbolic = String(localized: "Symbolic Link", comment: "Symbolic link type")
        static let alias = String(localized: "Finder Alias", comment: "Finder alias type")
        static let symbolicDescription = String(localized: "Unix symlink, works in Terminal", comment: "Symbolic link description")
        static let aliasDescription = String(localized: "Finder alias, macOS apps only", comment: "Alias description")
    }
    
    // MARK: - Error Messages
    enum Error {
        static let title = String(localized: "Error", comment: "Error title")
        static let invalidName = String(localized: "Invalid Name", comment: "Invalid name error title")
        static let alreadyExists = String(localized: "Already Exists", comment: "Already exists error title")
        static let nameEmpty = String(localized: "Name cannot be empty", comment: "Empty name error")
        static let nameInvalidChars = String(localized: "Name cannot contain / or :", comment: "Invalid characters error")
        static let nameInvalidCharsExtended = String(localized: "Folder name cannot contain : / or \\ characters.", comment: "Invalid characters extended error")
        static let fileNameInvalidCharsExtended = String(localized: "File name cannot contain : / or \\ characters.", comment: "Invalid file name characters extended error")
        static let invalidNameGeneric = String(localized: "Invalid name", comment: "Generic invalid name error")
        static let folderNameEmpty = String(localized: "Folder name cannot be empty.", comment: "Folder name empty error")
        static let fileNameEmpty = String(localized: "File name cannot be empty.", comment: "File name empty error")
        static let failedToRemoveFile = String(localized: "Failed to remove existing file", comment: "Failed to remove file error")
        static let failedToCreateFolder = String(localized: "Failed to create folder.", comment: "Failed to create folder error")
        static let failedToCreateFile = String(localized: "Failed to create file.", comment: "Failed to create file error")
        static func folderAlreadyExists(_ path: String) -> String {
            String(localized: "A folder with this name already exists:\n\(path)", comment: "Folder already exists error")
        }
    }
    
    // MARK: - Path Input
    enum PathInput {
        static let placeholder = String(localized: "Enter path", comment: "Path input placeholder")
        static let applyChangesHelp = String(localized: "Apply changes (⏎)", comment: "Apply changes tooltip")
        static let cancelHelp = String(localized: "Cancel (⎋)", comment: "Cancel tooltip")
        static let pathLabel = String(localized: "Path", comment: "Path label")
        static let nameLabel = String(localized: "Name", comment: "Name label")
        static let folders = String(localized: "Folders", comment: "Path autocomplete section title")
        static let recent = String(localized: "Recent", comment: "Path autocomplete recent section title")
        static let subdirectories = String(localized: "Subdirectories", comment: "Path autocomplete child directories section title")
        static let select = String(localized: "Select", comment: "Path autocomplete keyboard hint")
        static let complete = String(localized: "Complete", comment: "Path autocomplete keyboard hint")
        static let open = String(localized: "Open", comment: "Path autocomplete keyboard hint")
        static let recentlyVisited = String(localized: "Recently visited here", comment: "Recent path tooltip")
        static func resultsCount(_ count: Int) -> String {
            String(localized: "\(count) results", comment: "Path autocomplete result count")
        }
    }
    
    // MARK: - Items Description
    enum Items {
        static func count(_ count: Int) -> String {
            String(localized: "\(count) items", comment: "Items count")
        }
    }
    
    // MARK: - Multi-Selection (Total Commander style)
    enum Selection {
        static let markByPattern = String(localized: "Mark by Pattern", comment: "Mark by pattern dialog title")
        static let unmarkByPattern = String(localized: "Unmark by Pattern", comment: "Unmark by pattern dialog title")
        static let patternHint = String(localized: "Use * and ? wildcards (e.g., *.txt, photo*)", comment: "Pattern hint")
        static func markedCount(_ count: Int) -> String {
            String(localized: "\(count) marked", comment: "Marked files count")
        }
        static func markedSize(_ size: String) -> String {
            String(localized: "\(size) selected", comment: "Marked files size")
        }
    }
    
    // MARK: - Batch Operations
    enum BatchOperation {
        // Operation types
        static let copying = String(localized: "Copying...", comment: "Copying operation")
        static let moving = String(localized: "Moving...", comment: "Moving operation")
        static let deleting = String(localized: "Deleting...", comment: "Deleting operation")
        static let packing = String(localized: "Packing...", comment: "Packing operation")
        static let copyCompleted = String(localized: "Copy completed", comment: "Completed copy operation title")
        static let moveCompleted = String(localized: "Move completed", comment: "Completed move operation title")
        static let deleteCompleted = String(localized: "Delete completed", comment: "Completed delete operation title")
        
        // Past tense
        static let copied = String(localized: "copied", comment: "Copied past tense")
        static let moved = String(localized: "moved", comment: "Moved past tense")
        static let deleted = String(localized: "deleted", comment: "Deleted past tense")
        static let packed = String(localized: "packed", comment: "Packed past tense")
        
        // Progress dialog
        static let currentFile = String(localized: "Current file:", comment: "Current file label")
        static let cancelled = String(localized: "Operation cancelled", comment: "Operation cancelled")
        static let showErrors = String(localized: "Show Errors", comment: "Show errors button")
        static let operationErrors = String(localized: "Operation Errors", comment: "Operation errors title")
        static let skipped = String(localized: "skipped", comment: "Skipped files result counter")
        static let failed = String(localized: "failed", comment: "Failed files result counter")
        static let nothingToDo = String(localized: "Nothing to do", comment: "Completed operation without processed files")
        static func operationCount(_ count: Int, _ operation: String) -> String {
            String(localized: "\(count) \(operation)", comment: "Final operation result counter")
        }
        static func completedElapsed(_ summary: String, _ elapsed: String) -> String {
            String(localized: "\(summary) · elapsed \(elapsed)", comment: "Final operation summary with elapsed time")
        }
        
        static func timeRemaining(_ time: String) -> String {
            String(localized: "~\(time) remaining", comment: "Time remaining")
        }
        static func completedSuccess(_ count: Int, _ operation: String) -> String {
            String(localized: "\(count) files \(operation) successfully", comment: "Completed success")
        }
        static func completedWithErrors(_ success: Int, _ errors: Int) -> String {
            String(localized: "Completed: \(success) success, \(errors) errors", comment: "Completed with errors")
        }
        static func errorsCount(_ count: Int) -> String {
            String(localized: "\(count) errors occurred", comment: "Errors count")
        }
        
        // Confirmation dialogs for batch
        static func confirmCopy(_ count: Int, _ destination: String) -> String {
            String(localized: "Copy \(count) files to \(destination)?", comment: "Confirm batch copy")
        }
        static func confirmMove(_ count: Int, _ destination: String) -> String {
            String(localized: "Move \(count) files to \(destination)?", comment: "Confirm batch move")
        }
        static func confirmDelete(_ count: Int) -> String {
            String(localized: "Delete \(count) files?", comment: "Confirm batch delete")
        }
    }

    // MARK: - Archive Extension Mismatch
    enum ArchiveMismatch {
        static let title = String(localized: "Archive Extension Mismatch", comment: "Archive extension mismatch alert title")
        static let renameAndRetry = String(localized: "Rename and Retry", comment: "Confirm button for correcting an archive extension")
        static let progress = String(localized: "Archive extension mismatch", comment: "Archive progress message for an extension mismatch")
        static let cancelled = String(localized: "Archive extension was not corrected. Extraction cancelled.", comment: "Message shown when archive extension recovery is declined")
        static let renameFailedTitle = String(localized: "Could Not Rename Archive", comment: "Archive extension correction failure title")
        static func message(archiveName: String, expected: String, detected: String, suggestedName: String) -> String {
            String(localized: "\"\(archiveName)\" contains \(detected), but its extension indicates \(expected).\n\nRename it to \"\(suggestedName)\" and try again?", comment: "Archive extension mismatch confirmation message")
        }
        static func renameFailed(_ message: String) -> String {
            String(localized: "The archive extension could not be corrected.\n\n\(message)", comment: "Archive extension correction failure message")
        }
    }

    // MARK: - Archive Damage Report
    enum ArchiveDamage {
        static let title = String(localized: "Damaged Archive", comment: "Archive integrity damage alert title")
        static let progress = String(localized: "Archive is damaged — see the report", comment: "Archive progress message for a damaged archive")
    }

    // MARK: - AI Assistant
    enum AIAssistant {
        static let explainButton = String(localized: "Explain with AI…", comment: "Error alert button that asks the configured AI to explain the diagnostic")
        static let windowTitle = String(localized: "AI Explanation", comment: "Title of the AI explanation panel")
        static let contacting = String(localized: "Contacting the AI service…", comment: "AI explanation panel loading message")
        static let failedHint = String(localized: "Check the endpoint, model and API key in Settings → AI Assistant. Local servers must be running.", comment: "AI explanation panel hint shown after a failed request")
        static let openSettings = String(localized: "Open AI Settings", comment: "Button that opens the AI Assistant settings pane")
        static let enabledToggle = String(localized: "Enable AI explanations", comment: "AI Assistant settings toggle label")
        static let presetLabel = String(localized: "Provider preset:", comment: "AI Assistant settings preset picker label")
        static let baseURLLabel = String(localized: "Base URL:", comment: "AI Assistant settings base URL field label")
        static let modelLabel = String(localized: "Model:", comment: "AI Assistant settings model field label")
        static let apiKeyLabel = String(localized: "API key:", comment: "AI Assistant settings API key field label")
        static let apiKeyHelp = String(localized: "Stored in Keychain, never in plain files. Local servers usually need no key.", comment: "AI Assistant settings API key field help text")
        static let saveKey = String(localized: "Save Key", comment: "AI Assistant settings save API key button")
        static let deleteKey = String(localized: "Delete Key", comment: "AI Assistant settings delete API key button")
        static let keySaved = String(localized: "API key saved in Keychain.", comment: "AI Assistant settings status after saving the API key")
        static let keyDeleted = String(localized: "API key deleted from Keychain.", comment: "AI Assistant settings status after deleting the API key")
        static let keyMissing = String(localized: "No API key stored.", comment: "AI Assistant settings status when no API key exists")
        static let testConnection = String(localized: "Test Connection", comment: "AI Assistant settings connection test button")
        static let testing = String(localized: "Testing…", comment: "AI Assistant settings status while the connection test runs")
        static func testOK(_ reply: String) -> String {
            String(localized: "Connection OK — reply: \(reply)", comment: "AI Assistant settings status after a successful connection test")
        }
        static func testFailed(_ message: String) -> String {
            String(localized: "Connection failed: \(message)", comment: "AI Assistant settings status after a failed connection test")
        }
        static let privacyNote = String(localized: "Only the diagnostic text shown in the error dialog is sent to the configured endpoint — never file contents. Nothing is sent automatically; only when you click \"Explain with AI\".", comment: "AI Assistant settings privacy note")
    }

    // MARK: - Connect to Server
    enum ConnectToServer {
        static let unsavedChangesTitle = String(localized: "Unsaved Changes", comment: "Connect to Server: unsaved-changes alert title")
        static let unsavedChangesMessage = String(localized: "The form has unsaved changes. Save them before continuing?", comment: "Connect to Server: unsaved-changes alert message")
        static let saveChanges = String(localized: "Save", comment: "Connect to Server: save button in unsaved-changes alert")
        static let discardChanges = String(localized: "Discard Changes", comment: "Connect to Server: discard button in unsaved-changes alert")
    }
}
