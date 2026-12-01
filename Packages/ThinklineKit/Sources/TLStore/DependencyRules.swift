import Foundation

enum DependencyRules {
    static func wouldCycle(adding edge: DependencyEdge, existing: [DependencyEdge]) -> Bool {
        if edge.blockerId == edge.blockedId {
            return true
        }
        let outgoing = Dictionary(grouping: existing, by: \.blockerId)
        var pending = [edge.blockedId]
        var seen = Set<String>()
        while let node = pending.popLast() {
            if node == edge.blockerId {
                return true
            }
            guard seen.insert(node).inserted else {
                continue
            }
            for next in outgoing[node] ?? [] {
                pending.append(next.blockedId)
            }
        }
        return false
    }

    static func isStartable(
        _ item: WorkItem,
        items: [String: WorkItem],
        edges: [DependencyEdge]
    ) -> Bool {
        guard item.status == .open else {
            return false
        }
        let incoming = edges.filter { $0.blockedId == item.id }
        for edge in incoming where edge.kind == .requires && !edge.isOptional {
            guard let blocker = items[edge.blockerId], satisfies(blocker) else {
                return false
            }
        }
        let requiredGroups = Dictionary(grouping: incoming.filter {
            $0.kind == .alternative && !$0.isOptional
        }, by: { $0.groupKey ?? "" })
        for group in requiredGroups.values {
            let satisfied = group.contains { edge in
                guard let blocker = items[edge.blockerId] else {
                    return false
                }
                return satisfies(blocker)
            }
            if !satisfied {
                return false
            }
        }
        return true
    }

    static func siblingIdsToDismiss(of itemId: String, edges: [DependencyEdge]) -> [String] {
        let memberships = edges.filter { $0.kind == .alternative && $0.blockerId == itemId }
        var ids: [String] = []
        for membership in memberships {
            let siblings = edges.filter {
                $0.kind == .alternative
                    && $0.blockedId == membership.blockedId
                    && $0.groupKey == membership.groupKey
                    && $0.blockerId != itemId
            }
            ids.append(contentsOf: siblings.map(\.blockerId))
        }
        return ids
    }

    static func subgraph(
        from root: String,
        items: [WorkItem],
        edges: [DependencyEdge]
    ) -> DependencySubgraph {
        var ids: Set<String> = [root]
        var grew = true
        while grew {
            grew = false
            for edge in edges where ids.contains(edge.blockerId) || ids.contains(edge.blockedId) {
                if ids.insert(edge.blockerId).inserted {
                    grew = true
                }
                if ids.insert(edge.blockedId).inserted {
                    grew = true
                }
            }
        }
        return DependencySubgraph(
            items: items.filter { ids.contains($0.id) }.sorted { $0.title < $1.title },
            edges: edges.filter { ids.contains($0.blockerId) && ids.contains($0.blockedId) }
                .sorted { $0.id < $1.id }
        )
    }

    private static func satisfies(_ item: WorkItem) -> Bool {
        item.status == .done || item.status == .chosen
    }
}
