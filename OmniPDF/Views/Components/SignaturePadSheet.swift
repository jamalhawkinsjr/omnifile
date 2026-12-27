import SwiftUI
import PencilKit

/// Clean signature capture pad using Apple PencilKit (works smoothly with Apple Pencil & finger).
struct SignaturePadSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var canvasView = PKCanvasView()
    let onSave: (UIImage) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Draw your signature with Apple Pencil or finger")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                PencilCanvasRepresentable(canvasView: $canvasView, inkColor: .systemBlue, inkWidth: 3.5)
                    .frame(height: 240)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(OmniTheme.subtleBorder, lineWidth: 1.5)
                    )
                    .padding(.horizontal)

                HStack(spacing: 12) {
                    Button("Clear") {
                        canvasView.drawing = PKDrawing()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))

                    Button("Use Signature") {
                        let bounds = canvasView.drawing.bounds.isEmpty ? canvasView.bounds : canvasView.drawing.bounds.insetBy(dx: -8, dy: -8)
                        let img = canvasView.drawing.image(from: bounds, scale: 3.0)
                        onSave(img)
                        dismiss()
                    }
                    .buttonStyle(PrimaryRedButtonStyle())
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 20)
            .background(OmniTheme.canvasBackground)
            .navigationTitle("Add Signature")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct PencilCanvasRepresentable: UIViewRepresentable {
    @Binding var canvasView: PKCanvasView
    var inkColor: UIColor = .systemBlue
    var inkWidth: CGFloat = 3.0
    var showToolPicker: Bool = false

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PKCanvasView {
        canvasView.drawingPolicy = .anyInput
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.tool = PKInkingTool(.pen, color: inkColor, width: inkWidth)
        return canvasView
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        let picker = context.coordinator.toolPicker
        picker.setVisible(showToolPicker, forFirstResponder: uiView)
        if showToolPicker {
            picker.addObserver(uiView)
            uiView.becomeFirstResponder()
        }
    }

    final class Coordinator {
        let toolPicker = PKToolPicker()
    }
}
